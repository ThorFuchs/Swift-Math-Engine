#!/usr/bin/env python3
"""Reconstruct the only two production provider adaptations from donor blobs."""
import hashlib,json,pathlib,sys
root=pathlib.Path(sys.argv[1]).resolve()
cases={
 'Sources/RhoeMathFixtureKit/NativeLabReport.swift':[
  ('import CryptoKit\n','import SwiftMathDigest\n',1),
  ('SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()', 'Digest.hex(Digest.sha256(data))',1)],
 'Sources/RhoeMathContractFixtures/PinnedEvidenceStore.swift':[
  ('import CryptoKit\n','import SwiftMathDigest\n',1),
  ('var count = 0, hasher = SHA256()', 'var count = 0\n        var hasher = Digest.Accumulator()',1),
  ('func block(_ data: Data) throws {', 'func block(_ data: Data, hasher: inout Digest.Accumulator) throws {',1),
  ('count += data.count; hasher.update(data: data); try consume(data)', 'count += data.count; hasher.update(data); try consume(data)',1),
  ('try block(data)', 'try block(data, hasher: &hasher)',2),
  ('hasher.finalize().map { String(format: "%02x", $0) }.joined()', 'Digest.hex(hasher.finalize())',1),
  ('SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()', 'Digest.hex(Digest.sha256(data))',1)]}
def sha(data):return hashlib.sha256(data).hexdigest()
ledger=[]
for name,changes in cases.items():
    path=root/name; original=path.read_bytes(); source=original.decode()
    copy=root/'Docs/SM02.3.2/DonorSources'/(path.name+'.txt');copy.parent.mkdir(parents=True,exist_ok=True)
    if len(sys.argv)>2 and sys.argv[2]=='--apply':
        assert not copy.exists();copy.write_bytes(original)
    else:
        original=copy.read_bytes();source=original.decode()
    for old,new,count in changes:
        assert source.count(old)==count,(name,old,source.count(old));source=source.replace(old,new)
    result=source.encode()
    if len(sys.argv)>2 and sys.argv[2]=='--apply': path.write_bytes(result)
    else: assert path.read_bytes()==result,name
    ledger.append({'path':name,'donorSHA256':sha(original),'destinationSHA256':sha(result),'sourceWitness':str(copy.relative_to(root)),'edits':[{'before':a,'after':b,'count':n} for a,b,n in changes]})
out=root/'Docs/SM02.3.2/TransformationLedger.json'
if len(sys.argv)>2 and sys.argv[2]=='--apply':out.write_text(json.dumps(ledger,indent=2,sort_keys=True)+'\n')
else:assert json.loads(out.read_text())==ledger
print('verified two complete donor source reconstructions')
