#!/usr/bin/env python3
"""Check donor target edges, resource rules and the admitted digest substitutions."""
import json,pathlib,sys
raw=pathlib.Path(sys.argv[1]).read_text();obj,_=json.JSONDecoder().raw_decode(raw[raw.index('{'):])
targets={x['name']:x for x in obj['targets']};products={x['name']:x for x in obj['products']}
expected={
 'RhoeMathLayout':({'RhoeMathModel','RhoeMathFontData','RhoeMathNotation'},[]),
 'RhoeMathFixtureKit':({'RhoeMathModel','RhoeMathCatalog','RhoeMathNotation','RhoeMathTeX','RhoeMathLayout','SwiftMathDigest'},[{'path':'Resources','rule':{'process':{}}}]),
 'RhoeMathContractFixtures':({'RhoeMathModel','RhoeMathCatalog','RhoeMathFixtureKit','SwiftMathDigest'},[])}
for name,(deps,resources) in expected.items():
 t=targets[name];assert {x['byName'][0] for x in t['dependencies']}==deps and t['resources']==resources
for name in ('RhoeMathLayout','RhoeMathFixtureKit'):assert products[name]['targets']==[name]
print('verified original layout and fixture graph, processing rules and digest boundaries')
