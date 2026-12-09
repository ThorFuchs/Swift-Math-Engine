#!/usr/bin/env python3
"""Compare probe results with the committed coverage ledger, or rewrite the ledger.

Usage: python3 Tools/Coverage/ledger.py <results.jsonl> [--update]

A surface, documentation example or fixture is covered when, in at least one mode in
which KaTeX 0.19.1 accepts one of its inputs, the public MathMLEngine renders that input.
Without --update the script fails when anything covered in the ledger is no longer
covered, and also when something new is covered, so that every gain is recorded in the
same change that makes it.
"""
import collections, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
LEDGER = os.path.normpath(os.path.join(HERE, '..', '..', 'Docs', 'Coverage', 'ledger.json'))
GROUPS = (('surface', 'surfaces'), ('doc', 'docs'), ('fixture', 'fixtures'))

def evaluate(results_path):
    ok = {}
    for line in open(results_path):
        r = json.loads(line)
        ok[(r['source'], r['mode'])] = r['ok']
    entries = {g: {} for g, _ in GROUPS}
    for line in open(os.path.join(HERE, 'corpus.jsonl')):
        c = json.loads(line)
        passed = any(ok[(c['source'], m)] for m in c['modes'])
        e = entries[c['group']].setdefault(c['key'], dict(label=c['label'], covered=False, example=c['source']))
        if passed and not e['covered']:
            e.update(covered=True, example=c['source'])
    return entries

def render(entries):
    summary = {name: dict(covered=sum(e['covered'] for e in entries[g].values()), total=len(entries[g])) for g, name in GROUPS}
    lines = ['{', '"summary": ' + json.dumps(summary) + ',']
    for i, (g, name) in enumerate(GROUPS):
        lines.append(f'"{name}": [')
        rows = sorted(entries[g].items(), key=lambda kv: (kv[1]['label'], kv[0]))
        for j, (key, e) in enumerate(rows):
            row = dict(key=key, label=e['label'], status='covered' if e['covered'] else 'missing', example=e['example'])
            lines.append(json.dumps(row, ensure_ascii=False) + (',' if j < len(rows) - 1 else ''))
        lines.append(']' + (',' if i < len(GROUPS) - 1 else ''))
    lines.append('}')
    return '\n'.join(lines) + '\n', summary

def main():
    if len(sys.argv) not in (2, 3) or (len(sys.argv) == 3 and sys.argv[2] != '--update'):
        sys.exit(__doc__)
    entries = evaluate(sys.argv[1])
    text, summary = render(entries)
    for name, s in summary.items():
        print(f'{name:9} {s["covered"]:5} of {s["total"]:5} covered ({100 * s["covered"] / s["total"]:.1f} %)')
    if len(sys.argv) == 3:
        open(LEDGER, 'w').write(text)
        print('ledger updated:', os.path.relpath(LEDGER))
        return
    old = json.load(open(LEDGER))
    changes = collections.defaultdict(list)
    for g, name in GROUPS:
        before = {r['key']: r for r in old[name]}
        for key, e in entries[g].items():
            was = before.pop(key, None)
            if was is None:
                changes['added to the corpus'].append(f'{name}: {e["label"]}')
            elif was['status'] == 'covered' and not e['covered']:
                changes['REGRESSED'].append(f'{name}: {e["label"]}: {was["example"]}')
            elif was['status'] == 'missing' and e['covered']:
                changes['newly covered'].append(f'{name}: {e["label"]}: {e["example"]}')
        for key, r in before.items():
            changes['removed from the corpus'].append(f'{name}: {r["label"]}')
    if not changes:
        print('coverage matches the ledger')
        return
    for kind, items in changes.items():
        print(f'\n{kind} ({len(items)}):')
        for item in items[:200]:
            print('  ' + item)
    if 'REGRESSED' in changes:
        sys.exit('\ncoverage regressed; fix the regression, or update the ledger if the loss is intended')
    sys.exit('\ncoverage changed; record it with: bash Tools/Coverage/run.sh --update')

if __name__ == '__main__':
    main()
