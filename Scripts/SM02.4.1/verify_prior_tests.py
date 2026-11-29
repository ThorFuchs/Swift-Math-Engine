#!/usr/bin/env python3
"""Verify unchanged and reconstruct deliberately adapted donor test sources."""
import hashlib,json,pathlib
root=pathlib.Path(__file__).resolve().parents[2]
ledger=json.loads((root/'Docs/SM02.3.1/TestImportLedger.json').read_text());assert len(ledger['files'])==32
for row in ledger['files']:
 dest=root/row['destinationPath'];current=dest.read_bytes();actual=current
 if row['disposition']=='portable subset; native method deferred':
  original=(root/'Docs/SM02.3.1/DonorTests'/(dest.name+'.txt')).read_bytes();assert current==original
  s=original.decode();conditional='#if os(macOS)\nimport RhoeMathAppleFonts\n#endif\n';mark='\n#if os(macOS)\n@Test func w18CompatibilityBridgeCreatesOneRealVerifiedOwnerAndConservesOldProfile()'
  assert s.count(conditional)==1 and mark in s;actual=(s.replace(conditional,'').split(mark)[0].rstrip()+'\n').encode()
 assert hashlib.sha256(actual).hexdigest()==row['destinationSHA256']
 if row['disposition']=='unchanged': original=actual
 else:
  original=(root/'Docs/SM02.3.1/DonorTests'/(dest.name+'.txt')).read_bytes();s=original.decode()
  if row['disposition']=='Linux verified source input; macOS original bundle assertion':
   old='        let url = try XCTUnwrap(KaTeXFontAssets.fontURL(fileName: "KaTeX_Main-Regular.ttf"))'
   new='''        #if os(Linux)
        // The donor bundle accessor is qualified on macOS. Linux exercises the
        // same original, independently hash-verified font bytes from the checkout.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("Sources/RhoeMathKaTeXResources/Resources/Fonts/KaTeX_Main-Regular.ttf")
        #else
        let url = try XCTUnwrap(KaTeXFontAssets.fontURL(fileName: "KaTeX_Main-Regular.ttf"))
        #endif'''
   assert s.count(old)==1;s=s.replace(old,new)
  elif row['disposition']=='test-only provider import':
   assert s.count('import CryptoKit')==1;s=s.replace('import CryptoKit','#if os(Linux)\nimport Crypto\n#else\nimport CryptoKit\n#endif')
  else:
   assert row['disposition']=='portable subset; native method deferred'
   conditional='#if os(macOS)\nimport RhoeMathAppleFonts\n#endif\n';mark='\n#if os(macOS)\n@Test func w18CompatibilityBridgeCreatesOneRealVerifiedOwnerAndConservesOldProfile()'
   assert s.count(conditional)==1 and mark in s;s=s.replace(conditional,'').split(mark)[0].rstrip()+'\n'
  assert s.encode()==actual,row['destinationPath']
 assert hashlib.sha256(original).hexdigest()==row['originalSHA256']
 assert hashlib.sha1(b'blob '+str(len(original)).encode()+b'\0'+original).hexdigest()==row['donorBlob']
x=ledger['qualificationInput'];b=(root/x['path']).read_bytes();assert len(b)==x['bytes'] and hashlib.sha256(b).hexdigest()==x['sha256'] and hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==x['blob']
print('Verified 32 prior test identities, reconstructed prior portable W18 subset, and restored complete original W18 source.')
