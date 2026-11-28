#!/usr/bin/env python3
import hashlib, io, json, pathlib, sys, tarfile
archive=pathlib.Path('Docs/SM02.2/DonorOracleSources.tar.gz'); ledger=json.loads(pathlib.Path('Docs/SM02.2/DonorOracleSources.json').read_text()); root=pathlib.Path(sys.argv[1]); root.mkdir(parents=True,exist_ok=True)
expected={r['path']:r for r in ledger['files']}; seen=set()
with tarfile.open(archive,'r:gz') as tar:
 for member in tar:
  if member.isdir(): continue
  assert member.isfile() and member.name in expected and member.name not in seen and not member.name.startswith('/') and '..' not in pathlib.Path(member.name).parts
  row=expected[member.name]; data=tar.extractfile(member).read(); blob=hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
  assert len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256'] and blob==row['gitBlob'] and ('100755' if member.mode & 0o111 else '100644')==row['mode']
  target=root/member.name; target.parent.mkdir(parents=True,exist_ok=True); target.write_bytes(data); seen.add(member.name)
assert seen==set(expected)
print('Verified original donor source carrier:',len(seen),'files')
