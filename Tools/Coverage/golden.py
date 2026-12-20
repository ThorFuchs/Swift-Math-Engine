#!/usr/bin/env python3
"""Compare probe results with the golden corpus, or rewrite it.

Usage: python3 Tools/Coverage/golden.py <results.jsonl> [--target TARGET] [--update]

TARGET is mathml (the default), native-katex-fonts, native-opentype or native-ibm-plex,
as in ledger.py, or typst for the Typst export (TypstCoverageProbe), omml and odf for the
Office Math and OpenDocument exports (OMMLCoverageProbe, ODFCoverageProbe). The golden corpus is the regression oracle of ADR 0001: for every
corpus input that the target accepts it records a hash of the output, the MathML markup
and stylesheet for mathml, the drawing of the native display list for the native targets,
the Typst body and tag for typst, omml and odf.
An input that the target rejects has no row.

Each target has one file in Docs/Coverage/golden, one line per accepted input, sorted:
    <input key> <output hash>
The input key is the first 12 hex digits of SHA-256(mode NUL source), the output hash the
first 16 hex digits of the probe's digest.

Without --update the script fails when any input is newly accepted, newly rejected or
renders differently, and lists them. An intended change is recorded with --update in the
same commit, so that its diff shows how many inputs changed. When the check fails, the
new file is also printed as gzip and base64 between markers, so that a CI run on a
platform without a local toolchain (the native targets need macOS) can be recorded.
"""
import base64, gzip, hashlib, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
GOLDEN = os.path.normpath(os.path.join(HERE, '..', '..', 'Docs', 'Coverage', 'golden'))
TARGETS = {'mathml': ('mathml.txt', None),
           'native-katex-fonts': ('native-katex-fonts.txt', 'kaTeXFonts'),
           'native-opentype': ('native-opentype.txt', 'stixTwo'),
           'native-ibm-plex': ('native-ibm-plex.txt', 'ibmPlex'),
           'typst': ('typst.txt', 'typst'),
           'omml': ('omml.txt', 'omml'),
           'odf': ('odf.txt', 'odf')}
SHOWN = 15

def key(source, mode):
    return hashlib.sha256((mode + '\0' + source).encode()).hexdigest()[:12]

def evaluate(results_path, backend):
    rows, inputs, missing = {}, {}, 0
    for line in open(results_path):
        r = json.loads(line)
        if r.get('backend') != backend:
            continue
        k = key(r['source'], r['mode'])
        inputs[k] = (r['mode'], r['source'])
        if r['ok']:
            if not r.get('digest'):
                missing += 1
                continue
            rows[k] = r['digest'][:16]
    return rows, inputs, missing

def read(path):
    rows = {}
    if os.path.exists(path):
        for line in open(path):
            k, h = line.split()
            rows[k] = h
    return rows

def main():
    args, update, target = sys.argv[1:], False, 'mathml'
    if '--update' in args:
        args.remove('--update'); update = True
    if '--target' in args:
        i = args.index('--target'); target = args[i + 1]; del args[i:i + 2]
    if len(args) != 1 or target not in TARGETS:
        sys.exit(__doc__)
    name, backend = TARGETS[target]
    path = os.path.join(GOLDEN, name)
    rows, inputs, missing = evaluate(args[0], backend)
    if missing:
        sys.exit(f'golden {target}: {missing} accepted inputs carry no digest')
    text = ''.join(f'{k} {rows[k]}\n' for k in sorted(rows))
    if update:
        os.makedirs(GOLDEN, exist_ok=True)
        open(path, 'w').write(text)
        print(f'golden {target}: wrote {len(rows)} rows to {os.path.relpath(path)}')
        return
    golden = read(path)
    gained = sorted(k for k in rows if k not in golden)
    lost = sorted(k for k in golden if k not in rows)
    changed = sorted(k for k in rows if k in golden and rows[k] != golden[k])
    if not (gained or lost or changed):
        print(f'golden {target}: {len(rows)} accepted inputs render as recorded')
        return
    print(f'golden {target}: output changed; record it with --update if intended')
    for title, keys in (('newly accepted', gained), ('no longer accepted', lost), ('rendered differently', changed)):
        if not keys:
            continue
        print(f'  {title}: {len(keys)}')
        for k in keys[:SHOWN]:
            mode, source = inputs.get(k, ('?', '(not in this run)'))
            print(f'    {k} {mode}: {source[:160]}')
        if len(keys) > SHOWN:
            print(f'    … {len(keys) - SHOWN} more')
    blob = base64.b64encode(gzip.compress(text.encode(), mtime=0)).decode()
    print(f'----- BEGIN golden/{name}.gz.b64 -----')
    for i in range(0, len(blob), 4000):
        print(blob[i:i + 4000])
    print(f'----- END golden/{name}.gz.b64 -----')
    sys.exit(1)

if __name__ == '__main__':
    main()
