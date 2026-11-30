#!/usr/bin/env python3
"""Reconstruct the sealed donor oracle and verify the original SwiftUI blobs."""
import hashlib,json,pathlib,subprocess,sys
repo=pathlib.Path(sys.argv[1]).resolve();out=pathlib.Path(sys.argv[2]).resolve()
subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.2/build_oracle.py'),str(repo),str(out)],check=True)
ledger=json.loads((repo/'Docs/SM02.4.3/ImportLedger.json').read_text())
oracle=json.loads((out/'oracle-source-ledger.json').read_text())
assert len(oracle['files'])==298
for x in ledger['files']:
 if x['role']!='production':continue
 path=pathlib.Path(x['path']);src=repo/path;data=src.read_bytes()
 assert len(data)==x['bytes'] and hashlib.sha256(data).hexdigest()==x['sha256'] and hashlib.sha1(b'blob '+str(len(data)).encode()+bytes([0])+data).hexdigest()==x['donorBlob']
 dest=out/path;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(data);dest.chmod(0o644)
 oracle['files'].append({'path':str(path),'blob':x['donorBlob'],'sha256':x['sha256'],'bytes':x['bytes'],'source':str(path)})
assert len(oracle['files'])==300
(out/'Package.swift').write_bytes((repo/'Docs/SM02.4.3/DonorWitness/Package.swift.txt').read_bytes())
target=out/'Sources/SwiftUIWitness';target.mkdir(parents=True);(target/'main.swift').write_bytes((repo/'Docs/SM02.4.3/DonorWitness/main.swift.txt').read_bytes())
(out/'oracle-source-ledger.json').write_text(json.dumps(oracle,sort_keys=True,indent=2)+'\n')
print('verified original donor oracle objects:',len(oracle['files']))
