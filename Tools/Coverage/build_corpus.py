#!/usr/bin/env python3
"""Regenerate Tools/Coverage/corpus.jsonl from the census, the documentation, the fixtures
and the hand probes.

Needs node. Every input is checked against the pinned KaTeX 0.19.1 distribution, and
only inputs that KaTeX accepts are kept, each with the modes in which it is accepted.
Run this only when the census, the fixtures, the hand probes or the probe rules change;
the gate itself (run.sh) uses the committed corpus and needs no node.

Usage: python3 Tools/Coverage/build_corpus.py
"""
import collections, glob, gzip, hashlib, html, json, os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, '..', '..'))
KATEX = os.path.join(ROOT, 'ThirdParty', 'KaTeX-0.19.1', 'Distribution', 'katex.js')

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
    for f in sorted(glob.glob(os.path.join(ROOT, 'Sources', 'SwiftMathFixtureKit', 'Resources', 'fixtures*.json'))):
        for fx in json.load(open(f)).get('fixtures', []):
            display = bool(fx.get('displayMode'))
            if (fx['source'], display) in seen:
                continue
            seen.add((fx['source'], display))
            yield dict(group='fixture', key=fx['id'], label=fx['id'], source=fx['source'], modes=['display' if display else 'inline'])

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
const pairs = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const out = pairs.map(([s, m]) => { try { katex.renderToString(s, {displayMode: m === 'display', throwOnError: true,
  strict: 'ignore', trust: false, maxExpand: 1000, macros: {}, output: 'mathml'}); return true; } catch (e) { return false; } });
fs.writeFileSync(process.argv[3], JSON.stringify(out));'''
    with tempfile.TemporaryDirectory() as tmp:
        src, dst = os.path.join(tmp, 'pairs.json'), os.path.join(tmp, 'accepted.json')
        json.dump(pairs, open(src, 'w'))
        subprocess.run(['node', '-e', script, KATEX, src, dst], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)  # \show and \message print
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
    cases += docs + list(fixtures())
    katex_accepts(cases)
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
    counts = collections.Counter(c['group'] for c in kept)
    print(f'{len(kept)} cases {dict(counts)}; {len(covered)} of {len(surfaces)} surfaces probed')
    if unprobed:
        sys.exit('surfaces without an accepted probe; add one to hand_probes.json or exclude it:\n  ' + '\n  '.join(unprobed))

if __name__ == '__main__':
    main()
