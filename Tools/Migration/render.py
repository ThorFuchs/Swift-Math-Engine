#!/usr/bin/env python3
"""Render one formula set as SVG with two swift-math builds (migration parity, #20).

Usage: python3 Tools/Migration/render.py <baseline swift-math> <migrated swift-math> <out.json>

The set is Tools/Migration/cases.json plus a fixed sample of 400 corpus inputs
(seed 20261221), each in the katex, stix and plex fonts. The sample leaves out
\\ce and \\pu, which the baseline rejects; that also keeps it, and the names
c000 to c399 in expected-coretext.txt, as they were before the corpus had them.
"""
import json, os, random, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
base, migrated, out_path = sys.argv[1:4]
cases = json.load(open(os.path.join(HERE, 'cases.json')))
corpus = [json.loads(line) for line in open(os.path.join(HERE, '..', 'Coverage', 'corpus.jsonl'))]
corpus = [row for row in corpus if row['group'] != 'chemistry' and not re.search(r'\\(ce|pu)(?![A-Za-z])', row['source'])]
random.seed(20261221)
for i, row in enumerate(random.sample(corpus, 400)):
    cases[f'c{i:03d}'] = row['source']
out = {}
for variant, binary in (('base', base), ('migrated', migrated)):
    for font in ('katex', 'stix', 'plex'):
        for name, tex in cases.items():
            p = subprocess.run([binary, 'render', '-', '--format', 'svg', '--font', font],
                               input=tex.encode(), capture_output=True)
            out.setdefault(f'{font}/{name}', {})[variant] = (p.returncode, p.stdout.decode(errors='replace'),
                                                              p.stderr.decode(errors='replace')[:200])
with open(out_path, 'w') as f:
    json.dump(out, f)
print(f'{len(out)} formula/font pairs rendered twice')
