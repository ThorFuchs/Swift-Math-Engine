#!/usr/bin/env python3
import hashlib, json, os, pathlib
ledger = json.loads(pathlib.Path('Docs/SM02.2/ImportedFiles.json').read_text())
for row in ledger['files']:
    p = pathlib.Path(row['path'])
    data = p.read_bytes()
    blob = hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()
    assert len(data) == row['bytes'] and hashlib.sha256(data).hexdigest() == row['sha256'] and blob == row['gitBlob'], row['path']
    assert ('100755' if p.stat().st_mode & 0o111 else '100644') == row['mode'], row['path']
print('Verified', len(ledger['files']), 'byte-identical donor files')
