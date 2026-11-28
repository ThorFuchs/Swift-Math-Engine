#!/usr/bin/env python3
"""Run the donor macOS pilot test in a fresh xctest process per case and stack."""
import argparse, hashlib, json, os, pathlib, subprocess, sys
p = argparse.ArgumentParser(); p.add_argument('--configuration', choices=['debug','release'], required=True); p.add_argument('--output', type=pathlib.Path, required=True); p.add_argument('--scratch-path')
a = p.parse_args(); a.output.mkdir(parents=True, exist_ok=True)
command = ['swift','build','--configuration',a.configuration,'--show-bin-path']
if a.scratch_path: command.extend(['--scratch-path', a.scratch_path])
binpath = pathlib.Path(subprocess.check_output(command, text=True).strip())
bundle = binpath / 'RhoeMathTeXTests.xctest'
binary = bundle / 'Contents/MacOS/RhoeMathTeXTests'
digest = hashlib.sha256(binary.read_bytes()).hexdigest()
commit = subprocess.check_output(['git','rev-parse','HEAD'], text=True).strip()
cases = ['simple','parameter','recursive','scoped','nested','brace','brace-dots','brace-dots-text']
rows = []
for case in cases:
    for mode in ('small','natural'):
        directory = a.output / (case + '-' + mode); directory.mkdir()
        env = os.environ.copy(); env.update(RHOE_S2_MACRO_WORKER_DIR=str(directory), RHOE_S2_MACRO_WORKER_CASE=case, RHOE_S2_MACRO_WORKER_STACK=mode, RHOE_S2_MACRO_WORKER_SOURCE=commit, RHOE_S2_MACRO_WORKER_BINARY=digest)
        command = ['xcrun','xctest','-XCTest','RhoeMathTeXTests.MacroPilotWorkerTests/testCrashIsolatedMacroPilotWorker',str(bundle)]
        (directory/'command.json').write_text(json.dumps(command)+'\n')
        try:
            result = subprocess.run(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=50)
            output, code = result.stdout, result.returncode
        except subprocess.TimeoutExpired as exc:
            output, code = exc.stdout or b'', 124
        (directory/'process.log').write_bytes(output); (directory/'process.exit').write_text(str(code)+'\n')
        assert code == 0, (case, mode, code)
        events = [json.loads(line) for line in (directory/'journal.jsonl').read_text().splitlines()]
        assert len(events) == 2 and [e['event'] for e in events] == ['CASE_START','CASE_END']
        for event in events:
            assert event['sourceSHA'] == commit and event['binarySHA256'] == digest and event['case'] == case and event['stackMode'] == mode and not event['isMainThread']
            if mode == 'small': assert 524288 <= event['actualStackBytes'] <= 544*1024
        assert hashlib.sha256((directory/'draft.json').read_bytes()).hexdigest() == events[1]['draftSHA256']
        rows.append({'case':case,'stackMode':mode,'actualStackBytes':events[1]['actualStackBytes'],'semantic':events[1]['semantic'],'draftSHA256':events[1]['draftSHA256']})
(a.output/'summary.json').write_text(json.dumps({'configuration':a.configuration,'source':commit,'binarySHA256':digest,'rows':rows},indent=2,sort_keys=True)+'\n')
print('Verified',len(rows),'isolated worker processes:',a.configuration)
