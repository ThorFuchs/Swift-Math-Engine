#!/usr/bin/env python3
"""Run finite crash-isolated public-engine worker witnesses against a built bundle."""
import argparse, fcntl, hashlib, json, os, re, shutil, signal, subprocess, sys, time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CASES = ('underbrace', 'mixed-v3', 'delimiter-v3', 'grouped-v4', 'recursive', 'relation-v15')
BASELINE = ROOT / 'Tests/Fixtures/RC1/RM01_2_S2_WORKER_BASELINE.json'
FLOOR = 3 * 1024**3


def output(*command):
    return subprocess.check_output(command, cwd=ROOT, text=True).strip()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def valid_toolchain(version, sdk):
    return bool(re.search(r'Apple Swift version 6\.4(?:\.|\s)', version)) and (sdk == '27' or sdk.startswith('27.'))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--scratch-path', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--configuration', choices=('debug', 'release'), required=True)
    parser.add_argument('--seconds-per-case', type=int, default=120)
    args = parser.parse_args()
    if sys.platform != 'darwin' or not 1 <= args.seconds_per_case <= 180:
        raise ValueError('macOS and a finite case deadline are required')
    scratch = args.scratch_path.resolve()
    destination = args.output.resolve()
    if destination.exists():
        raise ValueError('Refusing to overwrite an existing output directory')
    if output('git', 'status', '--porcelain', '--untracked-files=no'):
        raise ValueError('Tracked source must be clean')
    source = output('git', 'rev-parse', 'HEAD')
    tree = output('git', 'rev-parse', 'HEAD^{tree}')
    version = output('/usr/bin/xcrun', 'swift', '--version')
    sdk = output('/usr/bin/xcrun', '--sdk', 'macosx', '--show-sdk-version')
    if not valid_toolchain(version, sdk):
        raise ValueError('Swift 6.4 and macOS 27 SDK are required')
    lock = open('/tmp/rhoemath-studio-build.lock', 'a')
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    active = output('ps', '-axo', 'comm=').splitlines()
    builders = {'swift-build', 'swift-test', 'swiftc', 'swift-frontend', 'xcodebuild'}
    if any(Path(item.strip()).name in builders for item in active):
        raise ValueError('Another compiler is active')
    roots = {'system': Path('/'), 'checkout': ROOT, 'scratch': scratch, 'outputParent': destination.parent}
    def free():
        return {key: shutil.disk_usage(value).free for key, value in roots.items()}
    before = free()
    if min(before.values()) < FLOOR + 1024**3:
        raise ValueError('Insufficient floor, reserve and witness-output allowance')
    product = scratch / 'out' / 'Products' / args.configuration.capitalize()
    bundle = product / 'RhoeMathHeadlessTests.xctest'
    binary = bundle / 'Contents/MacOS/RhoeMathHeadlessTests'
    binary_sha = sha(binary.read_bytes())
    baseline = json.loads(BASELINE.read_text())
    if baseline['kind'] != 'RM01.2.S2WorkerSemanticBaseline.v1':
        raise ValueError('Unexpected baseline kind')
    destination.mkdir(parents=True, exist_ok=False)
    rows = []
    minimum = dict(before)
    stop = None
    caught = []
    def on_signal(number, _frame):
        caught.append(number)
    for number in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM):
        signal.signal(number, on_signal)
    print(json.dumps({'event': 'START', 'source': source, 'tree': tree, 'binarySHA256': binary_sha,
                      'configuration': args.configuration, 'cases': CASES, 'baselineSource': baseline['source']}), flush=True)
    for name in CASES:
        for mode in ('small', 'natural'):
            directory = destination / (name + '-' + mode)
            directory.mkdir()
            env = os.environ.copy()
            env.update(PACKAGE_RESOURCE_BUNDLE_PATH=str(product), RHOE_SHARED_WORKER_DIR=str(directory),
                       RHOE_SHARED_WORKER_CASE=name, RHOE_SHARED_WORKER_STACK=mode,
                       RHOE_SHARED_WORKER_SOURCE=source, RHOE_SHARED_WORKER_BINARY=binary_sha)
            command = ['/usr/bin/xcrun', 'xctest', '-XCTest',
                       'RhoeMathHeadlessTests.SharedExecutionWorkerTests/testCrashIsolatedSharedExecution', str(bundle)]
            start = time.monotonic()
            reason = None
            with (directory / 'xctest.log').open('wb') as log:
                process = subprocess.Popen(command, cwd=ROOT, env=env, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
                while process.poll() is None:
                    time.sleep(1)
                    current = free()
                    minimum = {k: min(minimum[k], current[k]) for k in minimum}
                    if caught:
                        reason = 'interrupted by signal ' + str(caught[0])
                    elif min(current.values()) < FLOOR:
                        reason = 'disk floor plus reserve'
                    elif time.monotonic() - start > args.seconds_per_case:
                        reason = 'case deadline'
                    if reason:
                        try:
                            os.killpg(process.pid, signal.SIGTERM)
                        except ProcessLookupError:
                            pass
                        break
                try:
                    code = process.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    os.killpg(process.pid, signal.SIGKILL)
                    code = process.wait()
            groups = output('ps', '-axo', 'pgid=').splitlines()
            group_open = str(process.pid) in {value.strip() for value in groups}
            rawlog = (directory / 'xctest.log').read_bytes()
            events = []
            error = None
            try:
                events = [json.loads(line) for line in (directory / 'journal.jsonl').read_text().splitlines()]
            except (ValueError, OSError) as exc:
                error = str(exc)
            starts = [e for e in events if e.get('event') == 'CASE_START']
            ends = [e for e in events if e.get('event') == 'CASE_END']
            semantic = None
            semantic_sha = None
            try:
                data = (directory / 'semantic.json').read_bytes()
                semantic = json.loads(data)
                semantic_sha = sha(data)
            except (ValueError, OSError) as exc:
                error = error or str(exc)
            start_event = starts[0] if len(starts) == 1 else {}
            end_event = ends[0] if len(ends) == 1 else {}
            stack = start_event.get('actualStackBytes')
            identities = (start_event.get('sourceSHA') == source and start_event.get('binarySHA256') == binary_sha
                          and end_event.get('sourceSHA') == source and end_event.get('binarySHA256') == binary_sha
                          and start_event.get('isMainThread') is False)
            stack_ok = isinstance(stack, int) and (mode != 'small' or 524288 <= stack <= 544 * 1024)
            baseline_case = baseline['cases'].get(name)
            conserved = None if baseline_case is None else semantic_sha == baseline_case['sha256'] and semantic == baseline_case['semantic']
            mathml_equal = None if name == 'recursive' or semantic is None else semantic.get('katexMathML') == semantic.get('opentypeMathML') and bool(semantic.get('katexMathML'))
            passed = (code == 0 and reason is None and error is None and len(starts) == len(ends) == 1
                      and identities and stack_ok and not group_open and semantic_sha == end_event.get('semanticSHA256')
                      and b'Executed 1 test' in rawlog and conserved is not False and mathml_equal is not False)
            row = {'case': name, 'mode': mode, 'exitCode': code, 'stopReason': reason,
                   'journalError': error, 'processGroupStillPresent': group_open, 'starts': len(starts), 'ends': len(ends),
                   'actualStackBytes': stack, 'requestedStackBytes': start_event.get('requestedStackBytes'),
                   'semanticSHA256': semantic_sha, 's2BaselineConserved': conserved,
                   'crossBackendMathMLEqual': mathml_equal, 'verifiedReturn': passed,
                   'logSHA256': sha(rawlog), 'seconds': round(time.monotonic() - start, 2)}
            rows.append(row)
            (destination / 'partial.json').write_text(json.dumps(rows, indent=2) + '\n')
            print(json.dumps(row), flush=True)
            if not passed:
                stop = 'witness did not return or failed its evidence checks'
                break
        if stop:
            break
    pairs = {}
    for name in CASES:
        matching = [row for row in rows if row['case'] == name and row['verifiedReturn']]
        pairs[name] = matching[0]['semanticSHA256'] == matching[1]['semanticSHA256'] if len(matching) == 2 else None
    receipt = {'source': source, 'tree': tree, 'swift': version, 'sdk': sdk, 'configuration': args.configuration,
               'binary': str(binary), 'binarySHA256': binary_sha, 'baselineSource': baseline['source'],
               'baselineSHA256': sha(BASELINE.read_bytes()), 'command': command, 'cases': rows,
               'semanticPairEquality': pairs, 'stopReason': stop, 'freeBefore': before,
               'minimumFree': minimum, 'freeAfter': free(), 'trackedStatusAfter': output('git', 'status', '--porcelain', '--untracked-files=no'),
               'scope': 'finite isolated worker witnesses; not a full regression, browser, GUI or release admission'}
    (destination / 'receipt.json').write_text(json.dumps(receipt, indent=2) + '\n')
    print(json.dumps({'event': 'END', 'cases': len(rows), 'pairEquality': pairs, 'stopReason': stop}), flush=True)
    return 0 if len(rows) == len(CASES) * 2 and all(row['verifiedReturn'] for row in rows) and all(v is True for v in pairs.values()) else 1


if __name__ == '__main__':
    sys.exit(main())
