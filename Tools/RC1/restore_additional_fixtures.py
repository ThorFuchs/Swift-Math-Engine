#!/usr/bin/env python3
"""Restore six byte-exact historical test inputs, without overwriting files."""
import argparse, gzip, hashlib, json, os, shutil, tempfile
from pathlib import Path

ROOT=Path(__file__).resolve().parents[2]
MANIFEST_SHA='b0a99ddf132147a111686854fe0d951b7cd218cc7d08160d176f91cbdb78aa25'
FLOOR=2*1024**3
RESERVE=1024**3

def digest_file(path):
    h=hashlib.sha256()
    with path.open('rb') as f:
        for chunk in iter(lambda:f.read(1024*1024),b''): h.update(chunk)
    return h.hexdigest()

def require(condition,message):
    if not condition: raise ValueError(message)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--root',type=Path,default=ROOT)
    p.add_argument('--fixture-dir',type=Path,default=ROOT/'Tests/Fixtures/RC1')
    args=p.parse_args();root=args.root.resolve();fixtures=args.fixture_dir.resolve()
    manifest=fixtures/'ADDITIONAL_MANIFEST.json'
    require(manifest.is_file() and not manifest.is_symlink() and digest_file(manifest)==MANIFEST_SHA,'fixture manifest mismatch')
    records=json.loads(manifest.read_bytes())
    require(records['kind']=='RC1.S0.AdditionalHistoricalFixtures.v1' and len(records['files'])==6,'invalid fixture manifest')
    pending=[]
    for item in records['files']:
        relative=Path(item['path']);require(not relative.is_absolute() and '..' not in relative.parts and relative.parts[0]=='Evidence','unsafe destination')
        z=fixtures/item['compressedFile'];require(z.parent==fixtures and z.is_file() and not z.is_symlink() and z.stat().st_size==item['compressedBytes'] and digest_file(z)==item['compressedSHA256'],'compressed fixture mismatch: '+item['name'])
        target=root/relative
        require(target.resolve().is_relative_to(root),'destination escapes root')
        for path in [target,*target.parents]:
            if path==root: break
            require(not path.is_symlink(),'symbolic link in destination')
        if target.exists():
            require(target.is_file() and target.stat().st_size==item['originalBytes'] and digest_file(target)==item['originalSHA256'],'existing destination differs: '+item['path'])
        else: pending.append((item,z,target))
    ancestor=root
    while not ancestor.exists(): ancestor=ancestor.parent
    require(shutil.disk_usage(ancestor).free>FLOOR+RESERVE+sum(x[0]['originalBytes'] for x in pending),'insufficient floor, reserve and fixture headroom')
    staged=[]
    try:
        for item,z,target in pending:
            target.parent.mkdir(parents=True,exist_ok=True)
            fd,name=tempfile.mkstemp(prefix='.rc1-fixture-',dir=target.parent);temp=Path(name);staged.append((temp,target))
            h=hashlib.sha256();count=0
            with os.fdopen(fd,'wb') as out, gzip.open(z,'rb') as source:
                while True:
                    require(shutil.disk_usage(target.parent).free>=FLOOR,'storage stop floor reached')
                    chunk=source.read(1024*1024)
                    if not chunk: break
                    count+=len(chunk);require(count<=item['originalBytes'],'decompression bound exceeded')
                    h.update(chunk);out.write(chunk)
                out.flush();os.fsync(out.fileno())
            require(count==item['originalBytes'] and h.hexdigest()==item['originalSHA256'],'decompressed input mismatch: '+item['name'])
            os.chmod(temp,0o644)
        for temp,target in staged: os.link(temp,target) # atomic exclusive create; never replace
    finally:
        for temp,_ in staged: temp.unlink(missing_ok=True)
    print(json.dumps({'result':'verified and restored','root':str(root),'inputCount':len(records['files']),'newFiles':len(pending),'manifestSHA256':MANIFEST_SHA,'scope':'Six original test inputs only; no admission or full-regression claim.'},indent=2))

if __name__=='__main__': main()
