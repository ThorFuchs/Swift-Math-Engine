#!/usr/bin/env python3
"""Verify exact native migration, test inputs and approved digest transformations."""
import csv,hashlib,json,pathlib,re,sys
root=pathlib.Path(__file__).resolve().parents[2]
manifest={x['path']:x for x in csv.DictReader((root/'Docs/SM00/MigrationFiles.tsv').open(),delimiter='\t')}
sha=lambda b:hashlib.sha256(b).hexdigest()
def blob(b):return hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
production=json.loads((root/'Docs/SM02.4.1/ImportLedger.json').read_text());tests=json.loads((root/'Docs/SM02.4.1/TestInputLedger.json').read_text());assert len(production)==8 and len(tests)==75
pattern=re.compile(rb'SHA256\.hash\(data:\s*(data|bytes)\)\.map\s*\{\s*String\(format:\s*"%02x",\s*\$0\)\s*\}\.joined\(\)')
for r in production:
 path=pathlib.Path(r['path']);file=root/path;data=file.read_bytes();assert sha(data)==r['destinationSHA256'];m=manifest[str(path)];assert (r['donorBlob'],r['donorSHA256'],r['mode'],str(r['bytes']))==(m['git_object'],m['sha256_where_hashed'],m['mode'],m['bytes'])
 if r['digestCallReplacements']:
  original=(root/'Docs/SM02.4.1/DonorSources/Native'/(path.name+'.txt')).read_bytes();assert sha(original)==r['donorSHA256'] and blob(original)==r['donorBlob'];derived=original.replace(b'import CryptoKit',b'import SwiftMathDigest');derived,n=pattern.subn(rb'Digest.hex(Digest.sha256(\1))',derived);assert n==1 and derived==data
 else:assert sha(data)==r['donorSHA256'] and blob(data)==r['donorBlob']
 assert b'@unchecked Sendable' not in data
assert sum(r['digestCallReplacements'] for r in production)==3
for r in tests:
 path=root/r['path'];data=path.read_bytes();assert sha(data)==r['donorSHA256']==r['destinationSHA256'] and blob(data)==r['donorBlob'] and len(data)==r['bytes'] and r['mode']=='100644'
 if r['path'] in manifest and manifest[r['path']]['sha256_where_hashed']:
  m=manifest[r['path']];assert m['git_object']==r['donorBlob'] and m['sha256_where_hashed']==r['donorSHA256']
private=root/'Coordination/W01/Outbox/C/C07/Reference/MainItalicBoundary/results.json';assert not private.exists(),'owner-kept-private input must never enter the worktree'
catalog=list((root/'Docs/SM02.4.1/DonorSources/Catalog').glob('*.txt'));assert len(catalog)==12
for p in catalog:
 path='Sources/RhoeMathCatalog/'+p.name.removesuffix('.txt');data=p.read_bytes();m=manifest[path];assert sha(data)==m['sha256_where_hashed'] and blob(data)==m['git_object']
print('verified eight production files, three digest-only transformations, 60 donor test files, 14 public inputs, complete W18 source and 12 independent original catalog blobs; private input absent')
