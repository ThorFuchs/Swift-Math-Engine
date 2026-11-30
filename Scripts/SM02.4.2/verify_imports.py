#!/usr/bin/env python3
import csv,hashlib,json,pathlib,stat,subprocess,sys
root=pathlib.Path(__file__).resolve().parents[2];M={r['path']:r for r in csv.DictReader((root/'Docs/SM00/MigrationFiles.tsv').open(),delimiter='\t')};source=json.loads((root/'Docs/SM02.4.2/ImportLedger.json').read_text());tests=json.loads((root/'Docs/SM02.4.2/TestInputLedger.json').read_text());assert len(source)==6 and len(tests)==29 and len({x['path'] for x in source+tests})==35
for r in source+tests:
 p=root/r['path'];b=p.read_bytes();h=hashlib.sha256(b).hexdigest();obj=hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest();mode='100755' if p.stat().st_mode & stat.S_IXUSR else '100644';assert len(b)==r['bytes'] and h==r['sha256']==r['destinationSHA256'] and obj==r['donorBlob']==r['destinationBlob'] and mode==r['mode'] and r['transformation']=='byte-identical',r['path']
 if r['path'] in M and M[r['path']]['sha256_where_hashed']:
  m=M[r['path']];assert (m['git_object'],m['mode'],m['sha256_where_hashed'])==(obj,mode,h)
 if '--tracked' in sys.argv:
  row=subprocess.check_output(['git','ls-files','--stage','--',r['path']],cwd=root,text=True).strip();meta,name=row.split('\t');gmode,goid,stage=meta.split();assert (name,gmode,goid,stage)==(r['path'],mode,obj,'0')
assert not (root/'Coordination/W01/Outbox/C/C07/Reference/MainItalicBoundary/results.json').exists()
print('verified six byte-identical donor production files, 21 original test sources, seven inputs and original supervised worker runner; private input absent')
