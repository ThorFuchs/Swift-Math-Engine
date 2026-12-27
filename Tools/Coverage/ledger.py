#!/usr/bin/env python3
"""Compare probe results with the committed coverage ledger, or rewrite the ledger.

Usage: python3 Tools/Coverage/ledger.py <results.jsonl> [--target TARGET] [--update]

TARGET is mathml (the default), native-katex-fonts, native-opentype or native-ibm-plex. Each target has
its own ledger in Docs/Coverage. A surface, documentation example or fixture is covered
when, in at least one mode in which KaTeX 0.19.1 accepts one of its inputs, the target
renders that input: the public MathMLEngine for mathml, the public FormulaRenderer as PDF
with the named backend for the native targets.
Without --update the script fails when anything covered in the ledger is no longer
covered, and also when something new is covered, so that every gain is recorded in the
same change that makes it.
"""
import collections, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
DOCS = os.path.normpath(os.path.join(HERE, '..', '..', 'Docs', 'Coverage'))
TARGETS = {'mathml': ('ledger.json', None),
           'native-katex-fonts': ('ledger-native-katex-fonts.json', 'kaTeXFonts'),
           'native-opentype': ('ledger-native-opentype.json', 'stixTwo'),
           'native-ibm-plex': ('ledger-native-ibm-plex.json', 'ibmPlex')}
GROUPS = (('surface', 'surfaces'), ('doc', 'docs'), ('fixture', 'fixtures'), ('katex-test', 'katexTests'), ('chemistry', 'chemistry'))

def evaluate(results_path, backend):
    ok, failures = {}, collections.Counter()
    for line in open(results_path):
        r = json.loads(line)
        if r.get('backend') != backend:
            continue
        ok[(r['source'], r['mode'])] = r['ok']
        if not r['ok']:
            failures[r['stage']] += 1
    entries = {g: {} for g, _ in GROUPS}
    for line in open(os.path.join(HERE, 'corpus.jsonl')):
        c = json.loads(line)
        passed = any(ok[(c['source'], m)] for m in c['modes'])
        e = entries[c['group']].setdefault(c['key'], dict(label=c['label'], covered=False, example=c['source']))
        if passed and not e['covered']:
            e.update(covered=True, example=c['source'])
    return entries, failures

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
    args, update, target = sys.argv[1:], False, 'mathml'
    if '--update' in args:
        args.remove('--update'); update = True
    if '--target' in args:
        i = args.index('--target'); target = args[i + 1] if i + 1 < len(args) else ''; del args[i:i + 2]
    if len(args) != 1 or target not in TARGETS:
        sys.exit(__doc__)
    name_, backend = TARGETS[target]
    ledger = os.path.join(DOCS, name_)
    entries, failures = evaluate(args[0], backend)
    text, summary = render(entries)
    print(f'{target}:')
    for name, s in summary.items():
        print(f'  {name:9} {s["covered"]:5} of {s["total"]:5} covered ({100 * s["covered"] / s["total"]:.1f} %)')
    print('  failed inputs by stage: ' + (', '.join(f'{k} {v}' for k, v in failures.most_common()) or 'none'))
    if update:
        open(ledger, 'w').write(text)
        print('ledger updated:', os.path.relpath(ledger))
        return
    if not os.path.exists(ledger):
        # First run of a new target, typically in CI on a platform without a
        # local toolchain: print the ledger so that it can be committed.
        print(f'----- BEGIN {name_} -----\n{text}----- END {name_} -----')
        sys.exit(f'\nno ledger for {target}; commit the ledger printed above as Docs/Coverage/{name_}')
    old = json.load(open(ledger))
    changes = collections.defaultdict(list)
    for g, name in GROUPS:
        before = {r['key']: r for r in old.get(name, [])}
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
    # Print the new ledger too, so that a CI run without a local toolchain can be recorded.
    print(f'----- BEGIN {name_} -----\n{text}----- END {name_} -----')
    tool = 'run.sh' if target == 'mathml' else 'native.py'
    sys.exit(f'\ncoverage changed; record it with: {"bash" if tool == "run.sh" else "python3"} Tools/Coverage/{tool} --update')

if __name__ == '__main__':
    main()
