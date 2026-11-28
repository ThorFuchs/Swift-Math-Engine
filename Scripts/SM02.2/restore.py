#!/usr/bin/env python3
"""Restore the five original fixture groups into an owned, empty root."""
import argparse, hashlib, json, os, pathlib, subprocess, sys

p = argparse.ArgumentParser()
p.add_argument('--root', required=True, type=pathlib.Path)
p.add_argument('--evidence', required=True, type=pathlib.Path)
a = p.parse_args()
root = a.root.resolve()
evidence = a.evidence.resolve()
if root.exists() and any(root.iterdir()):
    raise SystemExit('restore root must be empty')
root.mkdir(parents=True, exist_ok=True)
evidence.mkdir(parents=True, exist_ok=True)
fixtures = pathlib.Path('Tests/Fixtures/RC1')
sha = lambda b: hashlib.sha256(b).hexdigest()
load = lambda n: json.loads((fixtures / n).read_bytes())
groups = [
 ('admission', 'restore_admission_fixtures.py', load('Admission/MANIFEST.json')['files']),
 ('additional', 'restore_additional_fixtures.py', load('ADDITIONAL_MANIFEST.json')['files']),
 ('mathml', 'restore_mathml_reader_fixtures.py', load('MATHML_READERS_MANIFEST.json')['members']),
 ('k201', 'restore_k201_fixture.py', [load('K201_MANIFEST.json')['payload']]),
 ('o301', 'restore_o301_fixture.py', [load('O301_MANIFEST.json')['payload']]),
]
def run(label, script, target, expect_success):
    command = [sys.executable, 'Tools/RC1/' + script, '--root', str(target)]
    result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (evidence / (label + '.log')).write_bytes(result.stdout)
    (evidence / (label + '.exit')).write_text(str(result.returncode) + '\n')
    if (result.returncode == 0) != expect_success:
        raise RuntimeError(label + ' unexpected exit ' + str(result.returncode))
for name, script, rows in groups:
    run(name + '-first', script, root, True)
    run(name + '-repeat', script, root, True)
    row = rows[0]
    relative = row.get('restorePath', row.get('path'))
    conflict_root = root.parent / ('conflict-' + name)
    target = conflict_root / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(b'SM02.2 conflict sentinel\n')
    run(name + '-conflict', script, conflict_root, False)
    assert target.read_bytes() == b'SM02.2 conflict sentinel\n'

observations = []
for name, _, rows in groups:
    for row in rows:
        relative = row.get('restorePath', row.get('path'))
        file = root / relative
        digest = row.get('sha256', row.get('originalSHA256', row.get('uncompressedSHA256')))
        size = row.get('bytes', row.get('originalBytes', row.get('uncompressedBytes')))
        h = hashlib.sha256()
        with file.open('rb') as stream:
            for chunk in iter(lambda: stream.read(1048576), b''):
                h.update(chunk)
        assert file.stat().st_size == size and h.hexdigest() == digest, relative
        observations.append({'group': name, 'path': relative, 'bytes': size, 'sha256': digest})
assert len(observations) == 281
index = root / 'Evidence/Archive/INDEX.json'
index_hash = sha(index.read_bytes())
assert index_hash == 'c5d1f1e95c75323b82ee325f2f56be220e1ee1ccdd745678a725b699dec8b25a'
assert len(json.loads(index.read_bytes())['files']) == 2
(evidence / 'restored.json').write_text(json.dumps({'members': observations, 'derivedIndexSHA256': index_hash, 'status': 'verified'}, indent=2, sort_keys=True) + '\n')
print('Verified 281 historical inputs, two-record index, repeat restore and five conflicting-byte refusals')
