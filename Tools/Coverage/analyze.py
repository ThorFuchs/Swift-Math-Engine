import json, glob, collections
ref = json.load(open('reference.json'))
# A surface probe counts only if it contains the surface's own spelling.
for c in ref:
    if c['group'] == 'surface':
        sp = c['label'].split(' ', 1)[1]
        tok = sp[:sp.index('}') + 1] if sp.startswith('\\begin{') else sp
        if tok not in c['source']: c['katexInline'] = c['katexDisplay'] = False
eng = {}
for f in glob.glob('out*.json'):
    for o in json.load(open(f)): eng[(o['source'], o['display'])] = o
# The public profile tries every route in this order and keeps the first one
# that compiles the source and exports MathML (Sources/SwiftMathStructural/MathMLEngine.swift).
ORDER = ['math'] + ['RC1.S2.macro.shared.v%d' % v for v in range(15, 0, -1)] + [
    'RC1.S2.macro.builtins.v1', 'RC1.S2.macro.definitions.v2', 'RC1.S2.macro.definitions.v1',
    'RC1.S2.macro.structures.v2', 'RC1.S2.macro.structures.v1', 'RC1.S2.macro.symbols-scripts.v1', 'RC1.S2.macro.symbols.v1',
    'E26.text.inline.v4', 'E26.text.inline.v3', 'E26.text.inline.v2', 'E26.text.inline.v1']
def latest(o):
    for route in ORDER:
        if route in o['exported']: return (route, True)
    return (None, False)
def evaluate(c):
    """Best status of one candidate across the modes in which KaTeX accepts it."""
    best = None
    for disp, key in ((False, 'katexInline'), (True, 'katexDisplay')):
        if not c.get(key): continue
        o = eng.get((c['source'], disp))
        if o is None: continue
        route, ok = latest(o)
        if route and ok: s = (0, 'latest')
        elif o['exported']: s = (1, 'internal:' + ','.join(sorted(o['exported'])))
        elif o['compiled']: s = (2, 'compiles-no-mathml:' + ','.join(sorted(o['compiled'])) + (' latest-route='+route if route else ''))
        else: s = (3, 'rejected')
        if best is None or s[0] < best[0]: best = s
    return best
NAMES = {0: 'latest', 1: 'internal-only', 2: 'no-mathml', 3: 'rejected'}
report = {}
# surfaces
surf = collections.defaultdict(list)
for c in ref:
    if c['group'] == 'surface': surf[(c['key'], c['label'])].append(c)
rows = []
for (sid, label), cs in surf.items():
    ns, spelling = label.split(' ', 1)
    sts = [s for s in (evaluate(c) for c in cs) if s]
    if not sts: continue
    st = min(sts)
    ex = next(c['source'] for c in cs if evaluate(c) == st)
    rows.append(dict(namespace=ns, spelling=spelling, status=NAMES[st[0]], detail=st[1], example=ex))
# Structural tokens whose generic probes cannot isolate them; each was checked
# with the probe shown, on the latest route, compile and MathML export.
VERIFIED = {'\\\\': r'\begin{matrix}a\\b\end{matrix}', '\\begin': r'\begin{matrix}a\\b\end{matrix}',
            '\\end': r'\begin{matrix}a\\b\end{matrix}', '\\right': r'\left(x\right)',
            '\\hline': r'\begin{array}{c}\hline x\end{array}', '\\hdashline': r'\begin{array}{c} x \\ \hdashline y\end{array}'}
have = {r['spelling'] for r in rows if r['namespace'] == 'functions'}
for r in rows:
    if r['namespace'] == 'functions' and r['spelling'] in VERIFIED:
        r.update(status='latest', detail='latest (spot-checked probe)', example=VERIFIED[r['spelling']])
rows += [dict(namespace='functions', spelling=k, status='latest', detail='latest (spot-checked probe)', example=v)
         for k, v in VERIFIED.items() if k not in have]
docs = []
for c in ref:
    if c['group'] != 'doc': continue
    st = evaluate(c)
    if st: docs.append(dict(label=c['label'], key=c['key'], source=c['source'], status=NAMES[st[0]], detail=st[1]))
fx = []
for c in ref:
    if c['group'] != 'fixture': continue
    st = evaluate(c)
    if st: fx.append(dict(id=c['key'], source=c['source'], status=NAMES[st[0]], detail=st[1]))
json.dump(dict(surfaces=rows, docs=docs, fixtures=fx), open('coverage.json', 'w'), ensure_ascii=False, indent=0)
def table(items, keyf):
    t = collections.defaultdict(collections.Counter)
    for r in items: t[keyf(r)][r['status']] += 1
    return t
print('SURFACES'); 
for ns, cnt in sorted(table(rows, lambda r: r['namespace']).items()):
    tot = sum(cnt.values()); print(f'  {ns:18} {tot:5}  ' + '  '.join(f'{k}={cnt[k]}' for k in NAMES.values()))
allc = collections.Counter(r['status'] for r in rows); print('  TOTAL', sum(allc.values()), dict(allc))
dc = collections.Counter(r['status'] for r in docs); print('DOC EXAMPLES', sum(dc.values()), dict(dc))
fc = collections.Counter(r['status'] for r in fx); print('FIXTURES', sum(fc.values()), dict(fc))
ic = collections.Counter(d['detail'].split(':')[1] for d in rows + docs if d['status'] == 'internal-only')
print('internal-only routes (surfaces+docs):', ic.most_common(12))
