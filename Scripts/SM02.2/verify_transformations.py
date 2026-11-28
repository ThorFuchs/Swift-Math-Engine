#!/usr/bin/env python3
import hashlib,json,pathlib,tarfile
ledger=json.loads(pathlib.Path('Docs/SM02.2/TransformedTests.json').read_text());archive=pathlib.Path('Docs/SM02.2/DonorTransformedTests.tar.gz')
assert hashlib.sha256(archive.read_bytes()).hexdigest()==ledger['carrierSHA256']
expected={r['path']:r for r in ledger['files']};seen=set()
with tarfile.open(archive,'r:gz') as tar:
 for member in tar:
  if member.isdir():continue
  assert member.isfile() and member.name in expected and member.name not in seen
  row=expected[member.name];raw=tar.extractfile(member).read();blob=hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
  assert blob==row['donorBlob'] and hashlib.sha256(raw).hexdigest()==row['donorSHA256'] and ('100755' if member.mode & 0o111 else '100644')==row['donorMode']
  for transform in row['replacements']:
   if transform['kind']=='conditional-test-crypto-import': old,new=b'import CryptoKit',b'#if os(Linux)\nimport Crypto\n#else\nimport CryptoKit\n#endif'
   elif transform['kind']=='test-attribute-reader': old,new=b'.attribute(forName:',b'.sm02Attribute(forName:'
   else: raise ValueError('unknown transformation')
   assert raw.count(old)==transform['count'];raw=raw.replace(old,new)
  path=pathlib.Path(member.name);dst=path.read_bytes();assert ('100755' if path.stat().st_mode & 0o111 else '100644')==row['destinationMode'];assert raw==dst and hashlib.sha256(dst).hexdigest()==row['destinationSHA256'] and hashlib.sha1(b'blob '+str(len(dst)).encode()+b'\0'+dst).hexdigest()==row['destinationBlob'];seen.add(member.name)
assert seen==set(expected)
print('Verified',len(seen),'test source transformations against original donor bytes')
