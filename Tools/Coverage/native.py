#!/usr/bin/env python3
"""Native KaTeX coverage gate (macOS only).

Usage: python3 Tools/Coverage/native.py [--update | --profile | --dump-measurements]

Builds NativeCoverageProbe in release mode, renders every input of corpus.jsonl through
the public FormulaRenderer as PDF with the KaTeX fonts, with OpenType (STIX Two) and
with IBM Plex, and compares each backend with its ledger in Docs/Coverage (see ledger.py)
and with its golden corpus (see golden.py). With --update the ledgers and golden files
are rewritten from this run. --profile only times the font owners and a few whole
renders, to show where the time of a native render goes.

The corpus runs in shards. If a shard crashes or hangs, it runs again one input at a
time; the input that brings the probe down is recorded as failed at stage "crash" and
the rest of the shard continues. A crash is reported, so that it is fixed, but it
counts only as a missing input.

For runtime qualification on an older system, NATIVE_PROBE names a probe built
elsewhere, which is then used without building, and PROBE_LAUNCH a command that
runs it, such as `xcrun simctl spawn <device>` for an iOS Simulator
(Tools/Qualification/README.md).
"""
import json, os, shlex, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, '..', '..'))
CORPUS = os.path.join(HERE, 'corpus.jsonl')
SHARD = 4000
TIMEOUT = 1200
BACKENDS = ('kaTeXFonts', 'stixTwo', 'ibmPlex')
LAUNCH = shlex.split(os.environ.get('PROBE_LAUNCH', ''))

def inputs():
    seen, out = set(), []
    for line in open(CORPUS):
        c = json.loads(line)
        for mode in c['modes']:
            if (c['source'], mode) not in seen:
                seen.add((c['source'], mode)); out.append((c['source'], mode))
    return out

def run(probe, start, count, out, serial=False):
    cmd = LAUNCH + [probe, CORPUS, out, str(start), str(count)] + (['--serial'] if serial else [])
    err = out + '.stderr'
    try:
        with open(err, 'w') as e:
            code = subprocess.run(cmd, stderr=e, timeout=TIMEOUT).returncode
    except subprocess.TimeoutExpired:
        code = 'timeout'
    return code, open(err).read()

def report_gaps(results):
    """Inputs that the MathML ledger covers but a native backend does not draw,
    grouped by failure stage and message."""
    mathml = json.load(open(os.path.join(REPO, 'Docs', 'Coverage', 'ledger.json')))
    group_name = {'surface': 'surfaces', 'doc': 'docs', 'fixture': 'fixtures', 'katex-test': 'katexTests', 'chemistry': 'chemistry'}
    covered = {(g, r['key']) for g in group_name.values() for r in mathml.get(g, []) if r['status'] == 'covered'}
    wanted = {}
    for line in open(CORPUS):
        c = json.loads(line)
        if (group_name[c['group']], c['key']) in covered:
            for mode in c['modes']:
                wanted.setdefault((c['source'], mode), c['label'])
    for backend in BACKENDS:
        groups = {}
        for line in open(results):
            r = json.loads(line)
            if r['backend'] != backend or r['ok'] or r['stage'] == 'source' or (r['source'], r['mode']) not in wanted:
                continue
            message = (r['message'] or '')[:300]
            groups.setdefault((r['stage'], message), []).append((wanted[(r['source'], r['mode'])], r['mode'], r['source']))
        print(f'\nGAPS {backend}: {sum(map(len, groups.values()))} inputs that export as MathML but fail natively')
        for (stage, message), items in sorted(groups.items(), key=lambda kv: -len(kv[1])):
            labels = sorted({label for label, _, _ in items})
            print(f'  [{stage}] {len(items)} inputs, {len(labels)} items: {message}')
            print('      items: ' + '; '.join(labels[:12]) + (' …' if len(labels) > 12 else ''))
            for _, mode, source in items[:3]:
                print(f'      e.g. {mode}: {source}')

def report_routes(results):
    """How many inputs each internal route draws, per backend (ADR 0001: routes that
    draw nothing can be removed from latest)."""
    import collections
    counts = {b: collections.Counter() for b in BACKENDS}
    for line in open(results):
        r = json.loads(line)
        if r['ok']:
            counts[r['backend']][r.get('route') or '?'] += 1
    for backend in BACKENDS:
        print(f'\nROUTES {backend}: ' + ', '.join(f'{route} {n}' for route, n in counts[backend].most_common()))

def main():
    update = sys.argv[1:] == ['--update']
    if sys.argv[1:] not in ([], ['--update'], ['--profile'], ['--dump-measurements']):
        sys.exit(__doc__)
    os.chdir(REPO)
    probe = os.environ.get('NATIVE_PROBE')
    if not probe:
        subprocess.run(['swift', 'build', '-c', 'release', '--product', 'NativeCoverageProbe'], check=True)
        bin_path = subprocess.run(['swift', 'build', '-c', 'release', '--show-bin-path'], check=True,
                                  capture_output=True, text=True).stdout.strip()
        probe = os.path.join(bin_path, 'NativeCoverageProbe')
    if sys.argv[1:] == ['--profile']:
        sys.exit(subprocess.run(LAUNCH + [probe, '--profile']).returncode)
    if sys.argv[1:] == ['--dump-measurements']:
        # Printed as gzip and base64 between markers, so that a CI log carries it.
        import base64, gzip
        out = os.path.join(tempfile.mkdtemp(), 'measurements.json')
        subprocess.run(LAUNCH + [probe, '--dump-measurements', out], check=True)
        blob = base64.b64encode(gzip.compress(open(out, 'rb').read(), mtime=0)).decode()
        print('----- BEGIN measurements.json.gz.b64 -----')
        for i in range(0, len(blob), 4000):
            print(blob[i:i + 4000])
        print('----- END measurements.json.gz.b64 -----')
        return
    all_inputs = inputs()
    work = os.path.join(os.environ.get('RUNNER_TEMP') or tempfile.mkdtemp(), 'swift-math-native-coverage')
    os.makedirs(work, exist_ok=True)
    results, crashes = os.path.join(work, 'results.jsonl'), []
    with open(results, 'w') as sink:
        def collect(path):
            sink.write(open(path).read())
        pending = [(s, min(SHARD, len(all_inputs) - s)) for s in range(0, len(all_inputs), SHARD)]
        while pending:
            start, count = pending.pop(0)
            out = os.path.join(work, f'shard-{start}.jsonl')
            code, _ = run(probe, start, count, out)
            if code == 0:
                collect(out); print(f'inputs {start}..{start + count - 1}: done', flush=True); continue
            print(f'inputs {start}..{start + count - 1}: probe ended with {code}; running them one at a time', flush=True)
            code, err = run(probe, start, count, out, serial=True)
            if code == 0:
                collect(out); continue
            started = [int(x) for x in err.split() if x.isdigit()]
            culprit = started[-1] if started else start
            source, mode = all_inputs[culprit]
            crashes.append((culprit, source, mode, code))
            for backend in BACKENDS:
                sink.write(json.dumps(dict(source=source, mode=mode, backend=backend, ok=False, stage='crash',
                                           message=f'probe ended with {code}', milliseconds=0), ensure_ascii=False) + '\n')
            # Inputs before the culprit ran but their results were lost with the process.
            if culprit > start:
                pending.insert(0, (start, culprit - start))
            if culprit + 1 < start + count:
                pending.insert(1 if culprit > start else 0, (culprit + 1, start + count - culprit - 1))
    if crashes:
        print(f'\nCRASHES ({len(crashes)}): these inputs bring the native renderer down')
        for i, source, mode, code in crashes:
            print(f'  #{i} {mode} {code}: {source}')
    report_gaps(results)
    report_routes(results)
    failed = False
    for target in ('native-katex-fonts', 'native-opentype', 'native-ibm-plex'):
        print()
        for tool in ('ledger.py', 'golden.py'):
            cmd = [sys.executable, os.path.join(HERE, tool), results, '--target', target] + (['--update'] if update else [])
            failed |= subprocess.run(cmd).returncode != 0
    if failed:
        sys.exit(1)

if __name__ == '__main__':
    main()
