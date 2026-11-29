#!/usr/bin/env python3
"""Check exact donor font target dependencies and SwiftPM resource rules."""
import json,pathlib,sys
raw=pathlib.Path(sys.argv[1]).read_text();obj,_=json.JSONDecoder().raw_decode(raw[raw.index('{'):]);targets={t['name']:t for t in obj['targets']};products={p['name']:p for p in obj['products']}
expected={'RhoeMathFontData':({'RhoeMathModel','SwiftMathDigest'},[]),'RhoeMathKaTeXResources':(set(),[{'path':'Resources','rule':{'copy':{}}}]),'RhoeMathOpenTypeResources':({'RhoeMathModel','SwiftMathDigest'},[{'path':'Resources','rule':{'process':{}}}])}
for name,(deps,resources) in expected.items():
 t=targets[name];assert {d['byName'][0] for d in t['dependencies']}==deps and t['resources']==resources;assert products[name]['targets']==[name]
print('Verified three font target dependencies, products and original resource rules.')
