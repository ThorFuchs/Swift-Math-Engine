#!/usr/bin/env python3
"""Restore the exact historical inputs for the admission tests, fail closed."""
import argparse
import gzip
import hashlib
import json
import os
from pathlib import Path
import shutil
import tempfile

ROOT = Path(__file__).resolve().parents[2]
FIXTURES = ROOT / 'Tests/Fixtures/RC1/Admission'
MANIFEST_SHA256 = '73e4559420ffbac4e23494f07d943ccdf9746e0304aa606434d9586a493377ad'
FLOOR = 2 * 1024**3
RESERVE = 1024**3


def require(condition, message):
    if not condition:
        raise ValueError(message)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT)
    args = parser.parse_args()
    root = args.root.resolve()
    manifest_bytes = (FIXTURES / 'MANIFEST.json').read_bytes()
    require(hashlib.sha256(manifest_bytes).hexdigest() == MANIFEST_SHA256, 'manifest mismatch')
    manifest = json.loads(manifest_bytes)
    require(manifest['kind'] == 'RC1.RM01.1.AdmissionFixtureInputs.v1', 'unexpected manifest')
    require(len(manifest['files']) == 30, 'unexpected fixture count')
    pending = []
    destinations = set()
    for row in manifest['files']:
        rel = Path(row['path'])
        require(not rel.is_absolute() and '..' not in rel.parts and rel.parts[:2] == ('Evidence', 'Admission'), 'unsafe destination')
        require(row['path'] not in destinations, 'duplicate destination')
        destinations.add(row['path'])
        packed = FIXTURES / row['compressedFile']
        require(packed.parent == FIXTURES and packed.is_file() and not packed.is_symlink(), 'unsafe fixture')
        data = packed.read_bytes()
        require(len(data) == row['compressedBytes'] and hashlib.sha256(data).hexdigest() == row['compressedSHA256'], 'compressed input mismatch')
        raw = gzip.decompress(data)
        blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
        require(len(raw) == row['bytes'] and hashlib.sha256(raw).hexdigest() == row['sha256'] and blob == row['gitBlob'], 'historical input mismatch')
        target = root / rel
        require(target.resolve().is_relative_to(root), 'destination escapes root')
        for component in [target, *target.parents]:
            if component == root:
                break
            require(not component.is_symlink(), 'symbolic link in destination')
        if target.exists():
            require(target.is_file() and target.read_bytes() == raw, 'existing destination differs: ' + row['path'])
        else:
            pending.append((target, raw))
    ancestor = root
    while not ancestor.exists():
        ancestor = ancestor.parent
    require(shutil.disk_usage(ancestor).free > FLOOR + RESERVE + sum(len(raw) for _, raw in pending), 'insufficient floor, reserve and fixture headroom')
    for target, raw in pending:
        require(shutil.disk_usage(ancestor).free >= FLOOR, 'storage stop floor reached')
        target.parent.mkdir(parents=True, exist_ok=True)
        fd, name = tempfile.mkstemp(prefix='.rm01-admission-', dir=target.parent)
        try:
            with os.fdopen(fd, 'wb') as output:
                output.write(raw)
                output.flush()
                os.fsync(output.fileno())
            os.link(name, target)  # exclusive: do not overwrite existing evidence
        finally:
            os.unlink(name)
    print(json.dumps({'verified': len(manifest['files']), 'restored': len(pending), 'manifestSHA256': MANIFEST_SHA256,
                      'scope': 'Historical test inputs only; no new native execution or admission.'}, sort_keys=True))


if __name__ == '__main__':
    main()
