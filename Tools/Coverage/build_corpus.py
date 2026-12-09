import json, gzip, re, glob, sys, os
D = os.environ['DONOR'] + '/Specs/RC1/S0/'
cands = []  # (group, key, source, display)
# 1. KaTeX documentation examples
for l in gzip.open(D+'DOCUMENTED_FORMS.jsonl.gz','rt'):
    r = json.loads(l)
    spans = re.findall(r'`([^`]+)`', r['raw'])
    key = r['path']+':'+str(r['line'])
    if r['path'].endswith('support_table.md'):
        spans = spans[-1:]  # example column
    for i, s in enumerate(spans):
        s = s.strip()
        if not s or '\\' not in s and not re.search(r'[\^_{}]', s) and r['path'].endswith('supported.md'): continue
        cands.append(dict(group='doc', key=f'{key}#{i}', label=r.get('normalizedLabel') or r['raw'][:40], source=s, display=None))
# 2. Lab and fixture catalogue inputs
seen=set()
for f in sorted(glob.glob(os.environ['ENGINE'] + '/Sources/SwiftMathFixtureKit/Resources/fixtures*.json')):
    for fx in json.load(open(f)).get('fixtures', []):
        k=(fx['source'], bool(fx.get('displayMode')))
        if k in seen: continue
        seen.add(k)
        cands.append(dict(group='fixture', key=fx['id'], label=fx['id'], source=fx['source'], display=bool(fx.get('displayMode'))))
# 3. One probe per registered KaTeX surface
def probes(ns, s, cond):
    shape = (cond or {}).get('argumentShape') or {}
    req = shape.get('required') or shape.get('literalNumArgs') or 0
    opt = shape.get('optional') or 0
    if ns == 'symbols.math': return [s, '{'+s+'}', 'x'+s+'y', s+'x', s+'{x}']
    if ns == 'symbols.text': return ['\\text{'+s+'}', '\\text{a'+s+'}', '\\text{'+s+'a}', '\\text{'+s+'{a}}']
    if ns in ('functions','macros'):
        out = [s+'{x}'*req, s+'{x}'*req+' x', s+'{red}{x}', s+'{1em}'*max(req,1), s+'{1em}{1em}', s+'{x}', s+'{x}{y}', s+'{x}{y}{z}', s, s+' x', s+'(x'+'\\right)', s+'( x \\right)', '\\left('+s+' x\\right)', '\\left( x'+s+'| x\\right)', s+'x', s+'[2]{x}', s+'{a}{b}{c}', s+'{x}x', '\\begin{array}{c}'+s+'x\\end{array}', '\\text{'+s+'{a}}', '\\text{'+s+' a}', '\\href{https://a.b}{x}' if s=='\\href' else s, s+'{https://a.b}', s+'{https://a.b}{x}', s+'|x|', s+'+x+y', '\\begin{CD}A '+s+'{f}{} B\\end{CD}', '\\begin{CD}A @>a>> B \\end{CD}' ]
        return out
    if ns == 'environments':
        name = re.match(r'\\begin\{([^}]*)\}', s).group(1)
        body = 'a&b\\\\c&d'
        return ['\\begin{%s}%s\\end{%s}'%(name,body,name), '\\begin{%s}{cc}%s\\end{%s}'%(name,body,name), '\\begin{%s}{2}%s\\end{%s}'%(name,body,name),
                '\\begin{%s}a\\\\b\\end{%s}'%(name,name), '\\begin{%s}a\\end{%s}'%(name,name), '\\begin{%s}[c]{cc}%s\\end{%s}'%(name,body,name), '\\begin{%s}[t]a\\end{%s}'%(name,name)]
    if ns == 'grammar.family' or ns == 'grammar.implicit':
        return [ {'^':'x^2','_':'x_i','\\limits':'\\sum\\limits_a^b','\\nolimits':'\\sum\\nolimits_a^b',"'":"f'"}.get(s, s), 'x'+s+'y', s ]
    return []
for l in gzip.open(D+'SURFACES.jsonl.gz','rt'):
    r = json.loads(l)
    ns = r['namespace']; s = r['syntax'][0]
    ps = []
    for p in probes(ns, s, r['conditions']):
        if p not in ps: ps.append(p)
    for i,p in enumerate(ps):
        cands.append(dict(group='surface', key=r['surface_id'], label=ns+' '+s, source=p, display=None, order=i))
json.dump(cands, open('candidates.json','w'))
print(len(cands), {g: sum(1 for c in cands if c['group']==g) for g in ('doc','fixture','surface')})
