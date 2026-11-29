#!/usr/bin/env python3
"""Reconstruct only the five donor SHA-256 provider substitutions."""
import hashlib, json, pathlib, sys
root = pathlib.Path(__file__).resolve().parents[2]
changes = {
 'Sources/RhoeMathFontData/OpenTypeAccentRoleInventory.swift': ('SHA256.hash(data:rolesData).map({ String(format:"%02x",$0) }).joined()', 'Digest.hex(Digest.sha256(rolesData))'),
 'Sources/RhoeMathFontData/OpenTypeDecorationRoleInventory.swift': ('SHA256.hash(data:rolesData).map({ String(format:"%02x",$0) }).joined()', 'Digest.hex(Digest.sha256(rolesData))'),
 'Sources/RhoeMathFontData/OpenTypeFontData.swift': ('SHA256.hash(data: Data(bytes)).map { String(format: "%02x", $0) }.joined()', 'Digest.hex(Digest.sha256(bytes))'),
 'Sources/RhoeMathFontData/OpenTypeGSUBAccentInventory.swift': ('SHA256.hash(data:Data(table)).map { String(format:"%02x",$0) }.joined()', 'Digest.hex(Digest.sha256(table))'),
 'Sources/RhoeMathOpenTypeResources/OpenTypeMathResources.swift': ('SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined()', 'Digest.hex(Digest.sha256(data))'),
}
ledger=json.loads((root/'Docs/SM02.3.1/ImportLedger.json').read_text());assert len(ledger['files'])==78 and len(changes)==5
expected={e['path'] for e in ledger['files']};actual={str(p.relative_to(root)) for module in ('RhoeMathFontData','RhoeMathKaTeXResources','RhoeMathOpenTypeResources') for p in (root/'Sources'/module).rglob('*') if p.is_file()};assert actual==expected
for entry in ledger['files']:
 path=entry['path']; destination=root/path
 if path in changes:
  original=(root/'Docs/SM02.3.1/DonorSources'/(destination.name+'.txt')).read_bytes()
  assert hashlib.sha256(original).hexdigest()==entry['originalSHA256']
  text=original.decode(); old,new=changes[path];assert text.count('import CryptoKit')==1 and text.count(old)==1
  rebuilt=text.replace('import CryptoKit','import SwiftMathDigest').replace(old,new).encode()
  assert rebuilt==destination.read_bytes(),path
 else:
  original=destination.read_bytes();assert hashlib.sha256(original).hexdigest()==entry['originalSHA256'],path
 assert len(original)==entry['originalBytes'] and hashlib.sha1(b'blob '+str(len(original)).encode()+b'\0'+original).hexdigest()==entry['donorBlob'] and entry['mode']=='100644',path
 assert hashlib.sha256(destination.read_bytes()).hexdigest()==entry['destinationSHA256'],path
print('Reconstructed five digest substitutions and verified all 78 destination identities.')
