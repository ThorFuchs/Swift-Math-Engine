#!/usr/bin/env python3
"""Typst export gate: safety, compilation and the fidelity ledger.

Usage: python3 Tools/Coverage/typst.py <results.jsonl> [--typst PATH] [--update]

<results.jsonl> comes from TypstCoverageProbe. The gate fails when
  * an input that the TeX compiler accepts has no Typst output,
  * an output contains `#` outside the exporter's fixed templates (the output is
    embedded in documents as trusted Typst source, so it must never carry code),
  * an output does not compile, or compiles with a warning, with the pinned Typst
    CLI and only its embedded fonts,
  * the fidelity ledger Docs/Coverage/ledger-typst.json differs from this run.
A surface, documentation example or fixture of the corpus is exact when every
input of it that compiles renders as exact Typst in every mode; approximate when
one of them is approximate. An intended change is recorded with --update.

PATH defaults to $TYPST, then `typst` on the PATH. Its version must be the one
TypstEngine.typstVersion names.
"""
import collections, json, os, re, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
LEDGER = os.path.normpath(os.path.join(HERE, '..', '..', 'Docs', 'Coverage', 'ledger-typst.json'))
ENGINE = os.path.normpath(os.path.join(HERE, '..', '..', 'Sources', 'SwiftMathTypst', 'TypstEngine.swift'))
GROUPS = (('surface', 'surfaces'), ('doc', 'docs'), ('fixture', 'fixtures'), ('katex-test', 'katexTests'), ('chemistry', 'chemistry'))
SHOWN = 15
BATCH = 500

# Every form a `#` may take in the output. Each comes from a template of the exporter.
ALLOWED = re.compile(r'#(?:none|true|false|left|right|center|context |h\(|box\(|hide\(|scale\(|strike\(|link\(|text\(|rgb\("#[0-9a-f]{6,8}"\)'
                     r'|\(|-?[0-9.]+(?:em|pt|%|deg)(?![A-Za-z]))')


def unsafe_hashes(body):
    """The positions of `#` in math or code that no template allows; strings are skipped."""
    bad, i, n = [], 0, len(body)
    while i < n:
        c = body[i]
        if c == '\\':
            i += 2
            continue
        if c == '"':
            i += 1
            while i < n and body[i] != '"':
                i += 2 if body[i] == '\\' else 1
            i += 1
            continue
        if c == '#' and not ALLOWED.match(body, i):
            bad.append(i)
        i += 1
    return bad


def compile_batch(typst, work, name, items):
    """items: [(index, markup)]. Returns {index: (kind, message)} for errors and warnings."""
    problems, pending = {}, list(items)
    for _ in range(40):
        lines, where = ['#set page(width: 40cm, height: auto, margin: 1cm)', ''], {}
        for index, markup in pending:
            where[len(lines) + 1] = index
            lines.append(markup + ' \\')
        path = os.path.join(work, name + '.typ')
        open(path, 'w').write('\n'.join(lines) + '\n')
        r = subprocess.run([typst, 'compile', '--ignore-system-fonts', '--diagnostic-format', 'short', path,
                            os.path.join(work, name + '.pdf')], capture_output=True, text=True)
        failed = set()
        for line in r.stderr.splitlines():
            m = re.match(r'.*?\.typ:(\d+):\d+: (error|warning): (.*)', line)
            if m and int(m.group(1)) in where:
                index = where[int(m.group(1))]
                problems.setdefault(index, (m.group(2), m.group(3)))
                if m.group(2) == 'error':
                    failed.add(index)
        if r.returncode == 0:
            break
        if not failed:
            problems[('batch', name)] = ('error', r.stderr[:2000])
            break
        pending = [x for x in pending if x[0] not in failed]
    return problems


def ledger_entries(results):
    status = {}
    for r in results:
        if r['ok']:
            status[(r['source'], r['mode'])] = r['fidelity']
    entries = {g: {} for g, _ in GROUPS}
    for line in open(os.path.join(HERE, 'corpus.jsonl')):
        c = json.loads(line)
        modes = [status[(c['source'], m)] for m in c['modes'] if (c['source'], m) in status]
        e = entries[c['group']].setdefault(c['key'], dict(label=c['label'], status=None, example=None))
        if not modes:
            continue
        here = 'exact' if all(m == 'exact' for m in modes) else 'approximate'
        if e['status'] is None or (e['status'] == 'exact' and here == 'approximate'):
            if e['status'] is None or here == 'approximate':
                e.update(status=here, example=c['source'])
    for group in entries.values():
        for e in group.values():
            if e['status'] is None:
                e['status'] = 'rejected'
    return entries


def ledger_text(entries):
    summary = {}
    for group, name in GROUPS:
        c = collections.Counter(e['status'] for e in entries[group].values())
        summary[name] = {'exact': c['exact'], 'approximate': c['approximate'], 'total': len(entries[group])}
    lines = ['{', '"summary": ' + json.dumps(summary) + ',']
    for i, (group, name) in enumerate(GROUPS):
        rows = sorted(entries[group].items(), key=lambda kv: kv[1]['label'])
        lines.append(f'"{name}": [')
        lines.append(',\n'.join(json.dumps(dict(key=k, label=e['label'], status=e['status'], example=e['example']),
                                           ensure_ascii=False) for k, e in rows))
        lines.append(']' + (',' if i < len(GROUPS) - 1 else ''))
    lines.append('}')
    return '\n'.join(lines) + '\n', summary


def main():
    args, update = sys.argv[1:], False
    if '--update' in args:
        args.remove('--update'); update = True
    typst = os.environ.get('TYPST') or shutil.which('typst')
    if '--typst' in args:
        i = args.index('--typst'); typst = args[i + 1]; del args[i:i + 2]
    if len(args) != 1:
        sys.exit(__doc__)
    if not typst:
        sys.exit('typst: no Typst CLI; pass --typst PATH or set TYPST')
    pinned = re.search(r'typstVersion = "([^"]+)"', open(ENGINE).read()).group(1)
    version = subprocess.run([typst, '--version'], capture_output=True, text=True).stdout.split()
    if len(version) < 2 or version[1] != pinned:
        sys.exit(f'typst: the CLI is {" ".join(version)}, the engine writes for Typst {pinned}')

    results = [json.loads(line) for line in open(args[0])]
    status = 0
    unexported = [r for r in results if not r['ok'] and r['stage'] != 'source']
    if unexported:
        status = 1
        print(f'typst: {len(unexported)} accepted inputs have no Typst output')
        for r in unexported[:SHOWN]:
            print(f'    {r["mode"]}: {r["source"][:120]} -- {r["message"][:160]}')

    accepted = [r for r in results if r['ok']]
    unsafe = [(r, unsafe_hashes(r['body'])) for r in accepted]
    unsafe = [(r, bad) for r, bad in unsafe if bad]
    if unsafe:
        status = 1
        print(f'typst: {len(unsafe)} outputs contain # outside the templates')
        for r, bad in unsafe[:SHOWN]:
            print(f'    {r["mode"]}: {r["source"][:80]} -> …{r["body"][max(0, bad[0] - 20):bad[0] + 30]}…')

    items = [(i, ('$ ' + r['body'] + ' $') if r['mode'] == 'display' else ('$' + r['body'] + '$'))
             for i, r in enumerate(accepted)]
    batches = [items[a:a + BATCH] for a in range(0, len(items), BATCH)]
    problems = {}
    with tempfile.TemporaryDirectory() as work, ThreadPoolExecutor(os.cpu_count() or 2) as pool:
        for found in pool.map(lambda t: compile_batch(typst, work, 'b%03d' % t[0], t[1]), enumerate(batches)):
            problems.update(found)
    if problems:
        status = 1
        print(f'typst: {len(problems)} outputs do not compile cleanly with Typst {pinned}')
        for index, (kind, message) in list(problems.items())[:SHOWN]:
            if isinstance(index, tuple):
                print(f'    batch {index[1]}: {message[:300]}')
                continue
            r = accepted[index]
            print(f'    {kind} {r["mode"]}: {r["source"][:80]} -> {r["body"][:100]} -- {message[:120]}')
    else:
        print(f'typst: {len(accepted)} outputs compile with Typst {pinned}, no errors or warnings; no unsafe #')

    exact = sum(r['fidelity'] == 'exact' for r in accepted)
    print(f'typst: {exact} of {len(accepted)} outputs exact ({100 * exact / max(1, len(accepted)):.1f} %)')
    features = collections.Counter(f for r in accepted for f in r.get('approximations') or [])
    print('typst: approximations ' + ', '.join(f'{k} {v}' for k, v in features.most_common()))

    text, summary = ledger_text(ledger_entries(results))
    for name, s in summary.items():
        print(f'typst: {name} {s["exact"]} exact, {s["approximate"]} approximate of {s["total"]}')
    if update:
        open(LEDGER, 'w').write(text)
        print(f'typst: wrote {os.path.relpath(LEDGER)}')
    elif not os.path.exists(LEDGER) or open(LEDGER).read() != text:
        status = 1
        old = json.load(open(LEDGER)) if os.path.exists(LEDGER) else {}
        new = json.loads(text)
        print('typst: fidelity differs from the ledger; record it with --update if intended')
        for group, name in GROUPS:
            before = {e['key']: e['status'] for e in old.get(name, [])}
            for e in new[name]:
                if before.get(e['key']) != e['status']:
                    print(f'    {name}: {e["label"][:80]}: {before.get(e["key"])} -> {e["status"]}')
    sys.exit(status)


if __name__ == '__main__':
    main()
