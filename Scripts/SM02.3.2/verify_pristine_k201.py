#!/usr/bin/env python3
import hashlib,pathlib,sys
p=pathlib.Path(sys.argv[1]);h=hashlib.sha256()
with p.open('rb') as f:
    while True:
        data=f.read(65536)
        if not data:break
        h.update(data)
assert p.stat().st_size==132095485 and h.hexdigest()=='86a0753c9efc4dd328869fcdea63b61419760ed2c806ba7ac81eb147adbcc9f6'
print('original K201 corpus remains byte-identical after isolated mutation control')
