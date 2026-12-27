#!/usr/bin/env python3
"""Regenerate Tools/Coverage/corpus.jsonl from the census, the documentation, the fixtures,
KaTeX's own tests, the chemical formulas and the hand probes, and Tools/Coverage/rejected.jsonl from the inputs
KaTeX's tests expect it to reject.

Needs node and PyYAML. Every input is checked against the pinned KaTeX 0.19.1 distribution with its mhchem extension, and
only inputs that KaTeX accepts are kept, each with the modes in which it is accepted.
Run this only when the census, the fixtures, KaTeX's tests, the chemical formulas, the hand probes or the probe rules change;
the gate itself (run.sh) uses the committed corpus and needs no node.

Usage: python3 Tools/Coverage/build_corpus.py
"""
import collections, glob, gzip, hashlib, html, json, os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, '..', '..'))
KATEX = os.path.join(ROOT, 'ThirdParty', 'KaTeX-0.19.1', 'Distribution', 'katex.js')
MHCHEM = os.path.join(ROOT, 'ThirdParty', 'KaTeX-0.19.1', 'Source', 'contrib', 'mhchem', 'mhchem.js')
KATEX_TESTS = os.path.join(ROOT, 'ThirdParty', 'KaTeX-0.19.1', 'Source', 'test')

def documented_forms():
    for line in gzip.open(os.path.join(HERE, 'Census', 'DOCUMENTED_FORMS.jsonl.gz'), 'rt'):
        r = json.loads(line)
        spans = re.findall(r'`([^`]+)`', r['raw'])
        key = r['path'] + ':' + str(r['line'])
        if r['path'].endswith('support_table.md'):
            spans = spans[-1:]  # the example column
        for i, s in enumerate(spans):
            s = s.strip()
            if not s or ('\\' not in s and not re.search(r'[\^_{}]', s) and r['path'].endswith('supported.md')):
                continue
            yield dict(group='doc', key=f'{key}#{i}', label=r.get('normalizedLabel') or r['raw'][:40], source=s)

DOC_PAGES = {'supported.md': 'c288894ea2422cd6e1b1cec7ced0adac3b00ae3f8795e203a10ace4a82effc69',
             'support_table.md': 'c96f4387c87b00fd85da08772cbd7c2f9b5e7860188045c5562490001b1fcf16'}

def page_examples():
    """Every example on the pinned documentation pages: code spans, <code> blocks,
    code spans joined by <br> (one multi-line example) and the rendered $...$ forms.
    Inputs that KaTeX rejects (fragments, unsupported commands) are dropped later."""
    for name, sha in DOC_PAGES.items():
        path = os.path.join(ROOT, 'ThirdParty', 'KaTeX-0.19.1', 'Docs', name)
        data = open(path, 'rb').read()
        if hashlib.sha256(data).hexdigest() != sha:
            sys.exit(f'{path} does not match its pinned SHA-256')
        for n, line in enumerate(data.decode().split('\n'), 1):
            found = []
            for cell in line.split('|') if line.startswith('|') else [line]:
                spans = re.findall(r'`([^`]+)`', cell)
                found += spans
                if len(spans) > 1 and '<br>' in cell:
                    found.append('\n'.join(spans))
                for code in re.findall(r'<code>(.*?)</code>', cell):
                    # Markdown keeps a backslash escape before a backtick inside <code>.
                    found.append(html.unescape(re.sub(r'<br>', '\n', code).replace('&nbsp;', ' ')).replace('\\\\`', '\\`'))
                found += re.findall(r'\$\$(.+?)\$\$', cell)
                found += re.findall(r'(?<!\$)\$([^$]+)\$(?!\$)', cell)
            label = line.strip('| ')[:40]
            for i, s in enumerate(dict.fromkeys(f.strip() for f in found)):
                if s and ('\\' in s or re.search(r'[\^_{}]', s)) and not re.fullmatch(r'\.[a-z_]+', s):  # not CSS class names
                    yield dict(group='doc', key=f'docs/{name}:{n}#page{i}', label=label, source=s)

def fixtures():
    seen = set()
    catalogues = sorted(glob.glob(os.path.join(ROOT, 'Sources', 'SwiftMathFixtureKit', 'Resources', 'fixtures*.json')))
    for f in catalogues + [os.path.join(HERE, 'retired_fixtures.json')]:
        catalogue = json.load(open(f))
        for fx in [fx for group in catalogue.get('groups', []) for fx in group['fixtures']] + catalogue.get('fixtures', []):
            display = bool(fx.get('displayMode'))
            if (fx['source'], display) in seen:
                continue
            seen.add((fx['source'], display))
            yield dict(group='fixture', key=fx['id'], label=fx['id'], source=fx['source'], modes=['display' if display else 'inline'])

def katex_tests():
    """KaTeX 0.19.1's own test inputs: every template literal of test/katex-spec.ts
    that a test parses or builds with the default settings, and every case of the
    screenshot tests (test/screenshotter/ss_data.yaml) that needs no settings.
    Returns the cases to cover and the inputs the spec expects KaTeX to reject."""
    import yaml  # only the corpus build needs it
    spec = open(os.path.join(KATEX_TESTS, 'katex-spec.ts'), encoding='utf-8').read()
    cases, rejected, seen = [], [], set()
    pattern = re.compile(r'expect`((?:[^`\\]|\\.)*)`\.(not\.)?(toParse|toBuild)\(\)')
    for m in pattern.finditer(spec):
        source = m.group(1)  # the tests read these literals raw
        if '${' in source or source in seen:
            continue
        seen.add(source)
        line = spec.count('\n', 0, m.start()) + 1
        case = dict(group='katex-test', key=f'test/katex-spec.ts:{line}', label=f'katex-spec.ts:{line}', source=source)
        (rejected if m.group(2) else cases).append(case)
    screenshots = yaml.safe_load(open(os.path.join(KATEX_TESTS, 'screenshotter', 'ss_data.yaml'), encoding='utf-8'))
    for name, value in screenshots.items():
        value = dict(tex=value) if isinstance(value, str) else value
        if set(value) - {'tex', 'display', 'pre', 'post', 'styles', 'nosnap'} or value['tex'] in seen:
            continue  # macros or settings the corpus cannot carry
        seen.add(value['tex'])
        cases.append(dict(group='katex-test', key=f'test/screenshotter/ss_data.yaml:{name}', label=f'screenshot {name}',
                          source=value['tex'], modes=['display' if value.get('display') else 'inline']))
    return cases, rejected

def chemistry():
    """Every argument of \\ce and \\pu in Tools/Chemistry/cases.txt."""
    for n, line in enumerate(open(os.path.join(HERE, '..', 'Chemistry', 'cases.txt'), encoding='utf-8'), 1):
        command, argument = line.rstrip('\n').split(' ', 1)
        yield dict(group='chemistry', key=f'cases.txt:{n}', label=f'\\{command} {argument}'[:40], source=f'\\{command}{{{argument}}}')

def generated_probes(ns, s, cond):
    shape = (cond or {}).get('argumentShape') or {}
    req = shape.get('required') or shape.get('literalNumArgs') or 0
    if ns == 'symbols.math':
        return [s, '{' + s + '}', 'x' + s + 'y', s + 'x', s + '{x}']
    if ns == 'symbols.text':
        return ['\\text{' + s + '}', '\\text{a' + s + '}', '\\text{' + s + 'a}', '\\text{' + s + '{a}}']
    if ns in ('functions', 'macros'):
        return [s + '{x}' * req, s + '{x}' * req + ' x', s + '{red}{x}', s + '{1em}' * max(req, 1), s + '{1em}{1em}',
                s + '{x}', s + '{x}{y}', s + '{x}{y}{z}', s, s + ' x', s + '(x\\right)', s + '( x \\right)',
                '\\left(' + s + ' x\\right)', '\\left( x' + s + '| x\\right)', s + 'x', s + '[2]{x}', s + '{a}{b}{c}',
                s + '{x}x', '\\begin{array}{c}' + s + 'x\\end{array}', '\\text{' + s + '{a}}', '\\text{' + s + ' a}',
                s + '{https://a.b}', s + '{https://a.b}{x}', s + '|x|', s + '+x+y',
                '\\begin{CD}A ' + s + '{f}{} B\\end{CD}', '\\begin{CD}A @>a>> B \\end{CD}']
    if ns == 'environments':
        name = re.match(r'\\begin\{([^}]*)\}', s).group(1)
        body = 'a&b\\\\c&d'
        return ['\\begin{%s}%s\\end{%s}' % (name, body, name), '\\begin{%s}{cc}%s\\end{%s}' % (name, body, name),
                '\\begin{%s}{2}%s\\end{%s}' % (name, body, name), '\\begin{%s}a\\\\b\\end{%s}' % (name, name),
                '\\begin{%s}a\\end{%s}' % (name, name), '\\begin{%s}[c]{cc}%s\\end{%s}' % (name, body, name),
                '\\begin{%s}[t]a\\end{%s}' % (name, name)]
    if ns in ('grammar.family', 'grammar.implicit'):
        first = {'^': 'x^2', '_': 'x_i', '\\limits': '\\sum\\limits_a^b', '\\nolimits': '\\sum\\nolimits_a^b', "'": "f'"}.get(s, s)
        return [first, 'x' + s + 'y', s]
    return []

def uses_spelling(probe, spelling):
    """Whether the probe contains the spelling as a token, as KaTeX's lexer splits it."""
    if spelling.startswith('\\begin{'):
        spelling = spelling[:spelling.index('}') + 1]
    if re.fullmatch(r'\\\\[a-zA-Z@]+', spelling):
        return False  # internal names such as \\atopfrac: the lexer reads \\ first, so no input can spell them
    control_word = re.fullmatch(r'\\[a-zA-Z@]+', spelling) is not None
    for m in re.finditer(re.escape(spelling), probe):
        backslashes = len(probe[:m.start()]) - len(probe[:m.start()].rstrip('\\'))
        if backslashes % 2:
            continue  # the match starts inside another control sequence
        if control_word and re.match(r'[a-zA-Z@]', probe[m.end():m.end() + 1]):
            continue  # \alphax is one control word, not \alpha
        return True
    return False

def katex_accepts(cases):
    """Adds 'modes' (the modes in which KaTeX accepts the source) to every case without one."""
    pairs = sorted({(c['source'], m) for c in cases for m in c.get('modes', ['inline', 'display'])})
    script = r'''
const katex = require(process.argv[1]);
const fs = require('fs');
new Function('katex', fs.readFileSync(process.argv[4], 'utf8').replace(/^\uFEFF/, '').replace('import katex from "katex";', ''))(katex);
const pairs = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const out = pairs.map(([s, m]) => { try { katex.renderToString(s, {displayMode: m === 'display', throwOnError: true,
  strict: 'ignore', trust: false, maxExpand: 1000, macros: {}, output: 'mathml'}); return true; } catch (e) { return false; } });
fs.writeFileSync(process.argv[3], JSON.stringify(out));'''
    with tempfile.TemporaryDirectory() as tmp:
        src, dst = os.path.join(tmp, 'pairs.json'), os.path.join(tmp, 'accepted.json')
        json.dump(pairs, open(src, 'w'))
        subprocess.run(['node', '-e', script, KATEX, src, dst, MHCHEM], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)  # \show and \message print
        accepted = {p for p, ok in zip(pairs, json.load(open(dst))) if ok}
    for c in cases:
        c['modes'] = [m for m in c.get('modes', ['inline', 'display']) if (c['source'], m) in accepted]

def main():
    hand = json.load(open(os.path.join(HERE, 'hand_probes.json')))
    cases, surfaces = [], []
    for line in gzip.open(os.path.join(HERE, 'Census', 'SURFACES.jsonl.gz'), 'rt'):
        r = json.loads(line)
        ns, s = r['namespace'], r['syntax'][0]
        label = ns + ' ' + s
        if label in hand['excluded'] or ns + ' *' in hand['excluded']:
            continue
        surfaces.append(label)
        seen = set()
        for p in generated_probes(ns, s, r['conditions']):
            if p not in seen and uses_spelling(p, s):
                seen.add(p)
                cases.append(dict(group='surface', key=r['surface_id'], label=label, source=p, generated=True))
        for p in hand['probes'].get(label, []):
            cases.append(dict(group='surface', key=r['surface_id'], label=label, source=p, generated=False))
    docs = list(documented_forms())
    known = {c['source'] for c in docs}
    for c in page_examples():
        if c['source'] not in known:
            known.add(c['source']); docs.append(c)
    tests, rejected = katex_tests()
    cases += docs + list(fixtures()) + tests + list(chemistry())
    katex_accepts(cases)
    katex_accepts(rejected)
    for c in cases:
        if c['group'] == 'surface' and not c['generated'] and len(c['modes']) == 0:
            sys.exit(f'hand probe rejected by KaTeX: {c["label"]}: {c["source"]}')
    kept = [c for c in cases if c['modes']]
    covered = {c['label'] for c in kept if c['group'] == 'surface'}
    unprobed = [s for s in surfaces if s not in covered]
    with open(os.path.join(HERE, 'corpus.jsonl'), 'w') as f:
        for c in kept:
            f.write(json.dumps(dict(group=c['group'], key=c['key'], label=c['label'], source=c['source'], modes=c['modes']),
                               ensure_ascii=False) + '\n')
    # Inputs a KaTeX test expects to fail, in the modes in which KaTeX rejects them:
    # the engine must reject them too (rejected.py).
    with open(os.path.join(HERE, 'rejected.jsonl'), 'w') as f:
        for c in rejected:
            modes = [m for m in ('inline', 'display') if m not in c['modes']]
            if modes:
                f.write(json.dumps(dict(group=c['group'], key=c['key'], label=c['label'], source=c['source'], modes=modes),
                                   ensure_ascii=False) + '\n')
    counts = collections.Counter(c['group'] for c in kept)
    print(f'{len(kept)} cases {dict(counts)}; {len(covered)} of {len(surfaces)} surfaces probed')
    if unprobed:
        sys.exit('surfaces without an accepted probe; add one to hand_probes.json or exclude it:\n  ' + '\n  '.join(unprobed))

if __name__ == '__main__':
    main()
