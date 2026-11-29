#!/usr/bin/env python3
"""Compare actual donor/destination artifacts and explicitly bound PDF metadata differences."""
import copy,hashlib,json,pathlib,re,sys
left,right,out=map(pathlib.Path,sys.argv[1:]);sha=lambda b:hashlib.sha256(b).hexdigest()
def load(p):return json.loads(p.read_text())
def pdfdiff(a,b):
 assert len(a)==len(b),'PDF length differs'
 patterns={'creationDate':rb'/CreationDate\s*\(([^)]*)\)','modificationDate':rb'/ModDate\s*\(([^)]*)\)','documentIDs':rb'/ID\s*\[\s*<([0-9a-fA-F]+)>\s*<([0-9a-fA-F]+)>\s*\]'}
 allowed=set();fields={}
 for name,pattern in patterns.items():
  x=list(re.finditer(pattern,a));y=list(re.finditer(pattern,b));assert len(x)==len(y)==1,name
  values=[]
  for g in range(1,x[0].re.groups+1):
   assert x[0].span(g)==y[0].span(g);span=x[0].span(g);allowed.update(range(*span));values.append({'offset':span[0],'length':span[1]-span[0],'donor':x[0].group(g).decode(),'destination':y[0].group(g).decode()})
  fields[name]=values
  if name=='documentIDs':assert len(values)==2 and values[0]['donor']==values[1]['donor'] and values[0]['destination']==values[1]['destination'] and all(len(v['donor'])==len(v['destination'])==32 for v in values)
  else:assert all(re.fullmatch(r"D:\d{14}Z00'00'",v['donor']) and re.fullmatch(r"D:\d{14}Z00'00'",v['destination']) for v in values)
 differences=[i for i,(x,y) in enumerate(zip(a,b)) if x!=y];assert set(differences)<=allowed,('unexplained PDF byte offsets',sorted(set(differences)-allowed)[:20]);return {'donorSHA256':sha(a),'destinationSHA256':sha(b),'equal':a==b,'differentBytes':len(differences),'allDifferencesWithinExplicitQuartzMetadata':True,'fields':fields}
ld,rd=load(left/'report.json'),load(right/'report.json');assert len(ld['records'])==len(rd['records'])==4 and len(ld['failures'])==len(rd['failures'])==7
assert ld['failures']==rd['failures'];expected={'katex-malformed':'source','katex-budget':'layout','opentype-malformed':'source','opentype-budget':'projection','katex-unsupported':'layout','opentype-unsupported':'layout','opentype-invalid-resource':'resources'};assert {x['id']:x['stage'] for x in ld['failures']}==expected and all(x['recovered'] for x in ld['failures'])
lr={x['id']:x for x in ld['records']};rr={x['id']:x for x in rd['records']};assert set(lr)==set(rr)=={'katex.pdf','katex.png','opentype.pdf','opentype.png'}
raw={}
for id in sorted(lr):
 a,b=lr[id],rr[id];afile=(left/id).read_bytes();bfile=(right/id).read_bytes();assert sha(afile)==a['rawSHA256'] and sha(bfile)==b['rawSHA256'] and len(afile)==a['byteCount'] and len(bfile)==b['byteCount']
 assert a['source']==b['source']==r'\frac{x}{y}' and a['resources'] and a['layout'] and a['viewport'] and a['compilerProducer'] and a['rendererRevision']
 if id.endswith('.pdf'):
  assert a['fontUses'] and a['fontUses']==a['replayFontUses'] and a['drawOperationCount']==a['replayDrawOperationCount'];raw[id]=pdfdiff(afile,bfile)
  replay=id.replace('.pdf','-replay.pdf');ap=(left/replay).read_bytes();bp=(right/replay).read_bytes();assert sha(ap)==a['replaySHA256'] and sha(bp)==b['replaySHA256'];raw[replay]=pdfdiff(ap,bp);raw[id+':donor-replay']=pdfdiff(afile,ap);raw[id+':destination-replay']=pdfdiff(bfile,bp)
 else:assert afile==bfile;raw[id]={'donorSHA256':sha(afile),'destinationSHA256':sha(bfile),'equal':True}
 ac=copy.deepcopy(a);bc=copy.deepcopy(b)
 for key in ('rawSHA256','replaySHA256'):ac.pop(key,None);bc.pop(key,None)
 assert ac==bc,('report differs outside separately checked raw PDF metadata',id)
lo={x['filename']:x for x in load(left/'reader.json')};ro={x['filename']:x for x in load(right/'reader.json')};assert set(lo)==set(ro)==set(raw)-{x for x in raw if ':' in x}
for name in lo:
 a,b=copy.deepcopy(lo[name]),copy.deepcopy(ro[name]);assert a.pop('rawSHA256')==sha((left/name).read_bytes()) and b.pop('rawSHA256')==sha((right/name).read_bytes());assert a==b and a['nontransparentPixels']>0 and a['inkBoundsPixels']
for backend in ('katex','opentype'):
 for observations in (lo,ro):
  a,b=observations[backend+'.pdf'],observations[backend+'-replay.pdf'];assert a['pixelSHA256']==b['pixelSHA256'] and a['mediaBox']==b['mediaBox'] and a['inkBoundsPixels']==b['inkBoundsPixels']
result={'schema':'SM02.4.2.render-comparison.v1','result':'matched','positiveArtifacts':4,'replayPDFs':2,'negativeControls':expected,'sameEngineRecovery':True,'rawArtifacts':raw,'artifactReader':{'donor':lo,'destination':ro},'scope':'Actual source compilation, resource preparation, layout, Quartz PDF/PNG output and native display-list PDF replay; decoded pixels and metadata are compared independently. PDF raw differences are only the recorded Quartz dates and document IDs; all other raw bytes match.'}
out.write_text(json.dumps(result,sort_keys=True,indent=2)+'\n');print('matched 4 real artifacts, 2 replays, 7 negatives; every PDF raw-byte difference accounted for')
