#!/usr/bin/env python3
"""Reconstruct scoped imports and verify all original Git/content identities."""
import hashlib,json,pathlib,subprocess,sys
root=pathlib.Path(__file__).resolve().parents[2]
sha=lambda b:hashlib.sha256(b).hexdigest()
blob=lambda b:hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
ledger=json.loads((root/'Docs/SM02.3.2/ImportLedger.json').read_text())
assert ledger['donorCommit']=='591a1745c4243d28b460c33d2fa47d94f05fbd51' and ledger['donorTree']=='b3dfe605a0668d522fbda513040958b39028c9ce'
members=ledger['members'];assert len(members)==len({x['path'] for x in members})==82
for name,n in [('RhoeMathLayout',44),('RhoeMathFixtureKit',36),('RhoeMathContractFixtures',2)]:
    selected=[x for x in members if x['path'].startswith('Sources/'+name+'/')];assert len(selected)==n
    assert {str(p.relative_to(root)) for p in (root/'Sources'/name).rglob('*') if p.is_file()}=={x['path'] for x in selected}
changed={'Sources/RhoeMathFixtureKit/NativeLabReport.swift','Sources/RhoeMathContractFixtures/PinnedEvidenceStore.swift'}
for row in members:
    path=root/row['destination'];original=(root/'Docs/SM02.3.2/DonorSources'/(path.name+'.txt')).read_bytes() if row['path'] in changed else path.read_bytes()
    assert row['path']==row['destination'] and row['mode']=='100644' and len(original)==row['bytes'] and blob(original)==row['donorGitBlob'] and sha(original)==row['sha256']
subprocess.run(['python3',str(root/'Scripts/SM02.3.2-transform.py'),str(root)],check=True)
tests=json.loads((root/'Docs/SM02.3.2/TestImportCandidates.json').read_text());assert len(tests)==len({t['destination'] for t in tests})
for row in tests:
    data=(root/row['destination']).read_bytes();assert row['mode']=='100644' and sha(data)==row['destinationSHA256']
    if not row['adaptations']:original=data
    else:
        original=(root/'Docs/SM02.3.2/DonorTests'/(pathlib.Path(row['donorPath']).name+'.txt')).read_bytes()
        transformed=original
        for adaptation in row['adaptations']:
            if adaptation=='conditional independent Crypto provider':
                assert transformed.count(b'import CryptoKit\n')==1
                transformed=transformed.replace(b'import CryptoKit\n',b'#if canImport(CryptoKit)\nimport CryptoKit\n#else\nimport Crypto\n#endif\n')
            elif adaptation=='Linux FoundationXML attribute enumeration':
                assert transformed.count(b'.attribute(forName:')==row['xmlLookupCount']
                transformed=transformed.replace(b'.attribute(forName:',b'.sm02Attribute(forName:')
            else:
                assert adaptation=='portable test slice; native Lab tests deferred'
                start=transformed.index(b'private func referenceKey(')
                end=transformed.index(b'#if os(macOS)\n@Test func w23StagedOriginalAssets',start)
                transformed=b'import Foundation\nimport Testing\nimport RhoeMathModel\nimport RhoeMathFixtureKit\n\n'+transformed[start:end].rstrip(b'\n')+b'\n'
        assert transformed==data
    assert sha(original)==row['donorSHA256'] and blob(original)==row['donorBlob']
inputs=json.loads((root/'Docs/SM02.3.2/InputNoticeLedger.json').read_text());assert len(inputs)==7
for row in inputs:
    data=(root/row['path']).read_bytes();assert row['mode']=='100644' and len(data)==row['bytes'] and sha(data)==row['sha256'] and blob(data)==row['gitBlob']
if '--tracked' in sys.argv:
    for path in [x['destination'] for x in members]+[x['destination'] for x in tests]+[x['path'] for x in inputs]:
        line=subprocess.check_output(['git','ls-files','-s','--',path],cwd=root,text=True).strip()
        identity,tracked=line.split('\t',1);mode,object_id,stage=identity.split()
        assert tracked==path and mode=='100644' and stage=='0' and object_id==blob((root/path).read_bytes()),path
print('verified',len(members),'production imports,',len(tests),'original test sources and',len(inputs),'input/notice identities')
