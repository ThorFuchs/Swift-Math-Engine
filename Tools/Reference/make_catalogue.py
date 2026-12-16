#!/usr/bin/env python3
"""Build SwiftMathReference's catalogue from the coverage corpus and the pinned KaTeX pages.

Every example on KaTeX 0.19.1's two documentation pages that KaTeX accepts is in
Tools/Coverage/corpus.jsonl (group "doc"), keyed by its page and line. This script
files each under the page's headings and writes Sources/SwiftMathReference/Resources/
catalogue.json. Run it after build_corpus.py changes the corpus:

    python3 Tools/Reference/make_catalogue.py
"""
import json, os, re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, '..', '..'))
DOCS = os.path.join(ROOT, 'ThirdParty', 'KaTeX-0.19.1', 'Docs')
PAGES = [('supported.md', 'functions', 'Supported Functions'), ('support_table.md', 'table', 'Support Table')]

def headings(name):
    """Line number -> (section, subsection) for every line of a page."""
    section, subsection, out = None, None, {}
    for n, line in enumerate(open(os.path.join(DOCS, name), encoding='utf-8').read().split('\n'), 1):
        if line.startswith('## '):
            section, subsection = line[3:].strip(), None
        elif line.startswith('### '):
            subsection = line[4:].strip()
        out[n] = (section, subsection)
    return out

def display(source, modes):
    """Display style for what KaTeX's pages show as blocks: environments and several rows."""
    if 'display' not in modes:
        return False
    if 'inline' not in modes:
        return True
    return bool(re.search(r'\\begin\{|\\\\|\n|\\displaystyle', source))

def main():
    examples = {name: [] for name, _, _ in PAGES}
    for line in open(os.path.join(ROOT, 'Tools', 'Coverage', 'corpus.jsonl'), encoding='utf-8'):
        r = json.loads(line)
        if r['group'] != 'doc':
            continue
        page, rest = r['key'].removeprefix('docs/').split(':', 1)
        examples[page].append((int(rest.split('#')[0]), r['source'], r['modes']))
    pages = []
    for name, ident, title in PAGES:
        where = headings(name)
        sections, seen = [], set()
        for n, source, modes in sorted(examples[name], key=lambda e: e[0]):
            if source in seen:
                continue
            seen.add(source)
            section, subsection = where[n]
            if section is None:
                continue
            if not sections or sections[-1]['title'] != section:
                sections.append({'title': section, 'groups': []})
            groups = sections[-1]['groups']
            if not groups or groups[-1]['title'] != (subsection or ''):
                groups.append({'title': subsection or '', 'examples': []})
            groups[-1]['examples'].append({'source': source, 'mode': 'display' if display(source, modes) else 'inline', 'line': n})
        pages.append({'id': ident, 'title': title, 'file': name, 'sections': sections})
    out = os.path.join(ROOT, 'Sources', 'SwiftMathReference', 'Resources', 'catalogue.json')
    with open(out, 'w', encoding='utf-8') as f:
        json.dump({'katexVersion': '0.19.1', 'pages': pages}, f, ensure_ascii=False, indent=1)
        f.write('\n')
    total = sum(len(g['examples']) for p in pages for s in p['sections'] for g in s['groups'])
    print(f'{total} examples in {sum(len(p["sections"]) for p in pages)} sections')

if __name__ == '__main__':
    main()
