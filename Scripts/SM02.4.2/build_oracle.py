#!/usr/bin/env python3
"""Reconstruct the exact selected donor tree from independently verified blobs."""
import csv,hashlib,json,os,pathlib,shutil,sys
repo=pathlib.Path(sys.argv[1]).resolve();out=pathlib.Path(sys.argv[2]).resolve();assert not out.exists();out.mkdir(parents=True)
targets={'RhoeMath','RhoeMathModel','RhoeMathNotation','RhoeMathCatalog','RhoeMathTeX','RhoeMathFontData','RhoeMathKaTeXResources','RhoeMathOpenTypeResources','RhoeMathLayout','RhoeMathAppleFonts','RhoeMathNativeContracts','RhoeMathMathML','RhoeMathQuartz','RhoeMathHeadless'}
rows=[r for r in csv.DictReader((repo/'Docs/SM00/MigrationFiles.tsv').open(),delimiter='\t') if r['donor_target'] in targets and r['path'].startswith('Sources/')]
assert len(rows)==298
records=[]
for r in rows:
 path=pathlib.Path(r['path']);current=repo/path;name=path.name
 choices=[current,repo/'Docs/SM02.4.1/DonorSources/Catalog'/(name+'.txt'),repo/'Docs/SM02.4.1/DonorSources/Native'/(name+'.txt'),repo/'Docs/SM02.3.1/DonorSources'/(name+'.txt')]
 expected=r['sha256_where_hashed'];assert len(expected)==64
 matches=[p for p in choices if p.is_file() and hashlib.sha256(p.read_bytes()).hexdigest()==expected]
 assert matches,(str(path),expected)
 data=matches[0].read_bytes();assert len(data)==int(r['bytes']) and hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()==r['git_object'] and r['mode']=='100644'
 dest=out/path;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(data);dest.chmod(0o644)
 records.append({'path':str(path),'blob':r['git_object'],'sha256':expected,'bytes':len(data),'source':str(matches[0].relative_to(repo))})
(out/'Package.swift').write_bytes((repo/'Docs/SM02.4.2/DonorWitness/Package.swift.txt').read_bytes())
(out/'Sources/RenderWitness').mkdir(parents=True);(out/'Sources/RenderWitness/main.swift').write_bytes((repo/'Docs/SM02.4.2/DonorWitness/main.swift.txt').read_bytes())
(out/'oracle-source-ledger.json').write_text(json.dumps({'donorCommit':'591a1745c4243d28b460c33d2fa47d94f05fbd51','donorTree':'b3dfe605a0668d522fbda513040958b39028c9ce','files':records},sort_keys=True,indent=2)+'\n')
print('verified selected donor blobs:',len(records))
