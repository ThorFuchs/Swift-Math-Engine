#!/usr/bin/env python3
"""Compare finite offscreen SwiftUI observations and preserve raw PNG identities."""
import hashlib,json,pathlib,sys
left,right,out=map(pathlib.Path,sys.argv[1:]);load=lambda p:json.loads(p.read_text());sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
expected={backend+'-'+scheme+'-'+surface for backend in ('katex','opentype') for scheme in ('light','dark') for surface in ('direct','formula')}
def read(root):
 records=load(root/'observations.json');reader=load(root/'reader.json');a={x['id']:x for x in records};b={x['filename'].removesuffix('.png'):x for x in reader};assert len(a)==len(b)==8 and set(a)==set(b)==expected
 for id in expected:
  path=root/(id+'.png');assert sha(path)==a[id]['pngSHA256']==b[id]['rawSHA256'] and b[id]['format']=='png' and b[id]['nontransparentPixels']>0 and b[id]['inkBoundsPixels']
  assert a[id]['width']==b[id]['pixelWidth'] and a[id]['height']==b[id]['pixelHeight'] and a[id]['capability']=='supported' and a[id]['accessibility']=='Independent native formula'
 return a,b
a,ar=read(left);b,br=read(right);raw={}
for id in sorted(expected):
 x=dict(a[id]);y=dict(b[id]);lh=x.pop('pngSHA256');rh=y.pop('pngSHA256');assert x==y,(id,'view observation changed')
 px=dict(ar[id]);py=dict(br[id]);lh2=px.pop('rawSHA256');rh2=py.pop('rawSHA256');assert lh==lh2 and rh==rh2 and px==py,(id,'decoded PNG differs')
 raw[id]={'donorSHA256':lh,'destinationSHA256':rh,'rawEqual':lh==rh}
report={'schema':'SM02.4.3.offscreen-comparison.v1','result':'matched','cases':len(expected),'rawPNG':raw,'scope':'Finite actual SwiftUI ImageRenderer and Canvas offscreen observations; not live GUI or complete SM03 equivalence.'}
out.write_text(json.dumps(report,sort_keys=True,indent=2)+'\n');print('matched eight donor/destination SwiftUI offscreen observations; raw PNG hashes retained')
