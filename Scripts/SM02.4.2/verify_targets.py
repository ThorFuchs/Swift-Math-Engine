#!/usr/bin/env python3
import json,pathlib,sys
raw=pathlib.Path(sys.argv[1]).read_text();j,_=json.JSONDecoder().raw_decode(raw[raw.index('{'):]);platform=sys.argv[2];t={x['name']:x for x in j['targets']};p={x['name']:x for x in j['products']};native={'RhoeMathQuartz','RhoeMathHeadless','RhoeMathQuartzTests','RhoeMathHeadlessTests'}
if platform=='linux':assert not native&set(t) and not {'RhoeMathQuartz','SwiftMathQuartz','RhoeMathHeadless','SwiftMathNative'}&set(p)
else:
 assert platform=='macos' and native<=set(t)
 assert {x['byName'][0] for x in t['RhoeMathQuartz']['dependencies']}=={'RhoeMathModel','RhoeMathNativeContracts'}
 assert {x['byName'][0] for x in t['RhoeMathHeadless']['dependencies']}=={'RhoeMath','RhoeMathModel','RhoeMathCatalog','RhoeMathTeX','RhoeMathNotation','RhoeMathMathML','RhoeMathAppleFonts','RhoeMathLayout','RhoeMathQuartz','RhoeMathOpenTypeResources','RhoeMathNativeContracts'}
 for product,target in [('RhoeMathQuartz','RhoeMathQuartz'),('SwiftMathQuartz','RhoeMathQuartz'),('RhoeMathHeadless','RhoeMathHeadless'),('SwiftMathNative','RhoeMathHeadless')]:assert p[product]['targets']==[target]
 graph=json.loads((pathlib.Path(__file__).resolve().parents[2]/'Docs/SM00/ProductGraph.json').read_text())
 for product in ('SwiftMathNative','SwiftMathQuartz'):
  expected=next(x for x in graph['products'] if x['product']==product);pending=list(p[product]['targets']);seen=set()
  while pending:
   name=pending.pop()
   if name in seen:continue
   seen.add(name)
   for dependency in t[name]['dependencies']:
    if 'byName' in dependency and dependency['byName'][0] in t:pending.append(dependency['byName'][0])
    elif 'target' in dependency and dependency['target'][0] in t:pending.append(dependency['target'][0])
  assert seen==set(expected['closure']),(product,sorted(seen-set(expected['closure'])),sorted(set(expected['closure'])-seen))
print('verified original Quartz/Headless edges, exact same-target aliases and Linux absence:',platform)
