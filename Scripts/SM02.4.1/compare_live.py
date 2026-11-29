#!/usr/bin/env python3
import hashlib,json,pathlib,sys
left,right,out=map(pathlib.Path,sys.argv[1:]);donor=left.read_bytes();destination=right.read_bytes()
assert donor==destination,'fresh donor and destination observations differ'
rows=json.loads(donor);assert len(rows)==30
ids=['fraction','radical','scripts','delimiter','operator','accent','table'];expected={}
for id in ids:
 expected['katex',id]='laidOut';expected['katex',id+'-budget']='failed'
 expected['opentype',id]='laidOut' if id in ('fraction','scripts','delimiter') else 'threw';expected['opentype',id+'-budget']='threw'
expected['katex','malformed']='source-refused';expected['opentype','malformed']='source-refused'
seen=set();results=[]
for r in rows:
 key=(r['backend'],r['id']);assert key in expected and key not in seen;seen.add(key)
 assert r['request']['sources']['primary']['text']==r['source']
 compiled=r['compilation']['completed']['_0'];comp=next(iter(compiled));outcome=r.get('outcome')
 result=next(iter(outcome)) if outcome else ('threw' if r.get('failure') else 'source-refused')
 assert result==expected[key],(key,result,expected[key])
 if result=='source-refused':assert comp=='rejected' and r['id']=='malformed'
 else:assert comp=='compiled'
 if result=='laidOut':
  assert next(iter(r['preparation']))=='prepared' and r['fontUses']
  assert r['outcome']['laidOut']['_0']['displayList']['operations']
 if result=='failed':assert next(iter(r['preparation']))=='prepared'
 if result=='threw':assert 'OpenTypeProjectionFailure' in r['failure'] and ('unsupportedFeature' in r['failure'] or 'resourceExhausted' in r['failure'])
 results.append({'backend':key[0],'case':key[1],'sourceUTF8SHA256':hashlib.sha256(r['source'].encode()).hexdigest(),'result':result,'verifiedFontUses':len(r['fontUses'])})
assert seen==set(expected)
result={'schema':'SM02.4.1.live-layout-comparison.v1','result':'byte-identical','donorSHA256':hashlib.sha256(donor).hexdigest(),'destinationSHA256':hashlib.sha256(destination).hexdigest(),'recordCount':len(rows),'cases':results,'scope':'Fresh MathEngine compiler output, original native font preparation and original layout. No raster/PDF or complete SM03 claim.'}
out.write_text(json.dumps(result,indent=2,sort_keys=True)+'\n');print(json.dumps({'result':result['result'],'records':len(rows),'sha256':result['donorSHA256']}))
