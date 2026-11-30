#!/usr/bin/env python3
"""Qualify the optional SwiftUI package graph without changing structural closure."""
import json,pathlib,sys
raw=pathlib.Path(sys.argv[1]).read_text();data,_=json.JSONDecoder().raw_decode(raw[raw.index('{'):]);platform=sys.argv[2]
targets={x['name']:x for x in data['targets']};products={x['name']:x for x in data['products']}
def dependencies(target):
 out=set()
 for entry in targets[target]['dependencies']:
  if 'byName' in entry:out.add(entry['byName'][0])
  elif 'target' in entry:out.add(entry['target'][0])
 return out
def closure(target):
 pending=[target];seen=set()
 while pending:
  name=pending.pop()
  if name in seen:continue
  seen.add(name);pending.extend(x for x in dependencies(name) if x in targets)
 return seen
structural=closure('SwiftMathStructural')
assert not structural & {'RhoeMathSwiftUI','RhoeMathQuartz','RhoeMathAppleFonts','RhoeMathLayout','RhoeMathNativeContracts'}
if platform=='linux':
 assert 'RhoeMathSwiftUI' not in targets and 'RhoeMathSwiftUITests' not in targets and 'SwiftMathSwiftUI' not in products
elif platform=='macos':
 assert dependencies('RhoeMathSwiftUI')=={'RhoeMathModel','RhoeMathQuartz'}
 assert products['SwiftMathSwiftUI']['targets']==['RhoeMathSwiftUI']
 graph=json.loads((pathlib.Path(__file__).resolve().parents[2]/'Docs/SM00/ProductGraph.json').read_text())
 expected=next(x for x in graph['products'] if x['product']=='SwiftMathSwiftUI')
 assert closure('RhoeMathSwiftUI')==set(expected['closure'])
 assert dependencies('RhoeMathSwiftUITests')=={'RhoeMathModel','RhoeMathContractFixtures','RhoeMathNativeContractFixtures','RhoeMathQuartz','RhoeMathSwiftUI'}
else:raise AssertionError('unknown platform')
print('optional SwiftUI graph and portable structural closure verified:',platform)
