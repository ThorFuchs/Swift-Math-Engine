#!/usr/bin/env python3
"""Negative KaTeX parity: inputs that KaTeX 0.19.1 rejects must be rejected.

Usage: python3 Tools/Coverage/rejected.py <results.jsonl> [--update]

The results are CoverageProbe's for Tools/Coverage/rejected.jsonl: the inputs that
KaTeX's own tests (test/katex-spec.ts) expect it to reject, each in the modes in which
the pinned katex.js rejects it (build_corpus.py writes the file).

Docs/Coverage/rejected-accepted.json lists the inputs the engine still accepts.
The gate fails when another input is accepted, and also when a listed input is
rejected now, so that every fix shrinks the list in the change that makes it.
--update rewrites the list from this run.
"""
import json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
KNOWN = os.path.normpath(os.path.join(HERE, '..', '..', 'Docs', 'Coverage', 'rejected-accepted.json'))

args = sys.argv[1:]
update = '--update' in args
args = [a for a in args if a != '--update']
if len(args) != 1:
    sys.exit(__doc__)
results = [json.loads(line) for line in open(args[0])]
accepted = sorted({(r['mode'], r['source']) for r in results if r['ok']})
if update:
    with open(KNOWN, 'w') as f:
        json.dump([dict(mode=m, source=s) for m, s in accepted], f, indent=1, ensure_ascii=False)
        f.write('\n')
    print(f'rejected: {len(accepted)} of {len(results)} inputs that KaTeX rejects are accepted; list updated')
    sys.exit(0)
known = {(e['mode'], e['source']) for e in json.load(open(KNOWN))} if os.path.exists(KNOWN) else set()
new = [a for a in accepted if a not in known]
fixed = sorted(known - set(accepted))
for title, items in (('accepted, but KaTeX rejects them', new), ('rejected now, remove them from the list', fixed)):
    if items:
        print(f'{len(items)} inputs {title}:')
        for mode, source in items:
            print(f'  {mode:7} {source}')
if new or fixed:
    sys.exit('record an intended change with: bash Tools/Coverage/run.sh --update')
print(f'rejected: {len(results) - len(accepted)} of {len(results)} inputs that KaTeX rejects are rejected; '
      f'{len(accepted)} known exceptions')
