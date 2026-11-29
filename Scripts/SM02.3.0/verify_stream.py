#!/usr/bin/env python3
"""Verify actual streamed corpus, known-answer, and publication-refusal observations."""
import json, pathlib, re, sys
root = pathlib.Path(sys.argv[1])
log = (root / 'test.log').read_text()
vectors = json.loads(pathlib.Path('Scripts/SM01/plan.json').read_text())['vectors']
seen = re.findall(r'SM023_VECTOR id=(\S+) bytes=([0-9a-f:]+) hex=([0-9a-f]{64})', log)
assert len(seen) == len({row[0] for row in seen}) == 7
assert {name: digest for name, _, digest in seen} == vectors
assert all(len(raw.split(':')) == 32 and raw.replace(':', '') == digest for _, raw, digest in seen)
streams = re.findall(r'SM023_STREAM id=(\S+) bytes=(\d+) maxChunk=(\d+) sha256=([0-9a-f]{64})', log)
expected = {'K201': (132095485, '86a0753c9efc4dd328869fcdea63b61419760ed2c806ba7ac81eb147adbcc9f6'),
            'O301': (7418322, '4136bd6d7cf5259cbf80e9c90c564e1313a8eb08e6c80fc57809fd3ae4c32b88')}
assert len(streams) == 2 and {k: (int(n), h) for k, n, _, h in streams} == expected
assert all(0 < int(size) <= 65536 for _, _, size, _ in streams)
refusals = re.findall(r'SM023_REFUSAL id=(\S+) published=(\S+)', log)
assert len(refusals) == 3 and dict(refusals) == {'altered':'false', 'truncated':'false', 'oversized':'false'}
report = {'vectors': vectors, 'streams': {k:{'bytes':int(n),'maxChunk':int(s),'sha256':h} for k,n,s,h in streams}, 'refusals':dict(refusals)}
(root / 'stream-controls.json').write_text(json.dumps(report, indent=2, sort_keys=True) + '\n')
print('Verified seven incremental known answers, two bounded original corpora and three no-publication refusals')
