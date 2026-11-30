#!/usr/bin/env python3
"""Verify byte-identical scoped SwiftUI imports against the sealed donor ledger."""
import hashlib,json,pathlib,stat,subprocess,sys,csv
root=pathlib.Path(__file__).resolve().parents[2]
ledger=json.loads((root/'Docs/SM02.4.3/ImportLedger.json').read_text());rows=ledger['files']
assert ledger['donorCommit']=='591a1745c4243d28b460c33d2fa47d94f05fbd51' and ledger['donorTree']=='b3dfe605a0668d522fbda513040958b39028c9ce'
assert len(rows)==5 and len({x['path'] for x in rows})==5 and sum(x['role']=='production' for x in rows)==2
manifest={x['path']:x for x in csv.DictReader((root/'Docs/SM00/MigrationFiles.tsv').open(),delimiter='\t')}
for x in rows:
 p=root/x['path'];b=p.read_bytes();oid=hashlib.sha1(b'blob '+str(len(b)).encode()+bytes([0])+b).hexdigest();mode='100755' if p.stat().st_mode & stat.S_IXUSR else '100644'
 assert len(b)==x['bytes'] and hashlib.sha256(b).hexdigest()==x['sha256'] and oid==x['donorBlob'] and mode==x['mode'] and x['transformation']=='byte-identical',x['path']
 if x['path'] in manifest:
  m=manifest[x['path']];assert m['git_object']==oid and m['mode']==mode
  if m['sha256_where_hashed']:assert m['sha256_where_hashed']==x['sha256']
 if '--tracked' in sys.argv:
  line=subprocess.check_output(['git','ls-files','--stage','--',x['path']],cwd=root,text=True).strip();meta,name=line.split('\t');gmode,goid,stage=meta.split();assert (name,gmode,goid,stage)==(x['path'],mode,oid,'0')
assert not (root/'Coordination/W01/Outbox/C/C07/Reference/MainItalicBoundary/results.json').exists()
print('verified two original SwiftUI views, three original test/support files and private-input exclusion')
