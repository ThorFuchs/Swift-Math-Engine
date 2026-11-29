#!/usr/bin/env python3
"""Verify the exact original font in the client's resolved Git checkout."""
import hashlib,pathlib,sys
p=pathlib.Path(sys.argv[1]);assert p.is_file() and not p.is_symlink();data=p.read_bytes()
assert len(data)==53580 and hashlib.sha256(data).hexdigest()=='d0332f52868370fd83ae7fa46470f90c8f2eab2fcf12bc4f88080b340c95a830'
print('Resolved checkout contains the exact original KaTeX Main-Regular bytes and SHA-256.')
