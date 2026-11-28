#!/usr/bin/env python3
"""Inventory vendored files from a clean, exact Swift Crypto 5.2.0 checkout."""
import hashlib, subprocess, sys
from pathlib import Path

root = Path(sys.argv[1]).resolve()
expected = 'b0b1963823fe828065ef49c09c8c9489f43cf7be'
assert subprocess.check_output(['git', '-C', str(root), 'rev-parse', 'HEAD'], text=True).strip() == expected
assert not subprocess.check_output(['git', '-C', str(root), 'status', '--porcelain'])
prefixes = ['Sources/CCryptoBoringSSL/', 'Sources/CXKCP/', 'Sources/CXKCPShims/', 'Sources/CryptoBoringWrapper/']
raw = subprocess.check_output(['git', '-C', str(root), 'ls-tree', '-rz', '--full-tree', expected])
print('path\tgit_blob\tbytes\tsha256\tattribution_basis')
for entry in raw.split(b'\0'):
    if not entry:
        continue
    meta, name = entry.split(b'\t', 1)
    path = name.decode()
    if not any(path.startswith(p) for p in prefixes):
        continue
    mode, typ, blob = meta.decode().split()
    assert mode == '100644' and typ == 'blob'
    data = (root / path).read_bytes()
    header = data[:3000].decode('utf-8', errors='replace').lower()
    if 'brian gladman' in header:
        basis = 'Gladman-notice-in-file'
    elif 'creativecommons.org/publicdomain/zero' in header:
        basis = 'XKCP-CC0-in-file'
    elif 'apache license' in header and 'public domain' in header and 'bernstein' in header:
        basis = 'Apache-2.0-and-public-domain-attribution-in-file'
    elif 'apache license' in header:
        basis = 'Apache-2.0-in-file'
    elif 'public domain' in header and 'bernstein' in header:
        basis = 'SUPERCOP-public-domain-attribution-in-file'
    elif path.startswith('Sources/CCryptoBoringSSL/third_party/fiat/'):
        basis = 'Fiat-upstream-LICENSE-and-AUTHORS-no-header'
    elif path.startswith('Sources/CCryptoBoringSSL/'):
        basis = 'BoringSSL-tree-LICENSE-no-recognized-header'
    elif path.startswith('Sources/CXKCP/'):
        basis = 'XKCP-metadata-or-configuration-no-recognized-header'
    else:
        basis = 'SwiftCrypto-metadata-or-configuration-no-recognized-header'
    print(f'{path}\t{blob}\t{len(data)}\t{hashlib.sha256(data).hexdigest()}\t{basis}')
