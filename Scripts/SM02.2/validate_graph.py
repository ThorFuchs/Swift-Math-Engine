#!/usr/bin/env python3
import json,pathlib,sys
raw=pathlib.Path(sys.argv[1]).read_text();obj,_=json.JSONDecoder().raw_decode(raw[raw.index('{'):]);targets={t['name']:t for t in obj['targets']}
products={p['name']:p for p in obj['products']};assert products['SwiftMathStructural']['targets']==['SwiftMathStructural']
seen=set();external=set();pending=['SwiftMathStructural']
while pending:
 name=pending.pop()
 if name in seen:continue
 seen.add(name)
 for dep in targets[name]['dependencies']:
  if 'byName' in dep: pending.append(dep['byName'][0])
  elif 'target' in dep: pending.append(dep['target'][0])
  elif 'product' in dep:
   assert dep['product'][3] == {'platformNames':['linux']}, dep
   external.add((dep['product'][0],dep['product'][1]))
  else:raise ValueError('Unknown target dependency: '+str(dep))
expected={'SwiftMathStructural','RhoeMath','RhoeMathModel','RhoeMathCatalog','RhoeMathNotation','RhoeMathTeX','RhoeMathMathML','SwiftMathDigest'}
assert seen==expected,(seen,expected);assert external=={('Crypto','swift-crypto')}
print(json.dumps({'product':'SwiftMathStructural','targets':sorted(seen),'conditionalExternalProducts':[{'name':x,'package':y} for x,y in sorted(external)],'status':'verified'},indent=2,sort_keys=True))
