#!/usr/bin/env python3
"""Restore the complete byte-exact K201 corpus without overwriting files."""
import argparse,gzip,hashlib,json,os,shutil,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--root',type=Path,default=ROOT);p.add_argument('--fixture-dir',type=Path,default=ROOT/'Tests/Fixtures/RC1');a=p.parse_args();root=a.root.resolve();fixtures=a.fixture_dir.resolve()
m=json.loads((fixtures/'K201_MANIFEST.json').read_bytes());payload=m['payload'];index=m['index']
def sha(b):return hashlib.sha256(b).hexdigest()
def require(ok,msg):
 if not ok:raise ValueError(msg)
require(m['kind']=='RC1.S0.K201PortableOriginal.v1','unexpected manifest')
require(payload['restorePath']=='Evidence/Admission/E18/K201/sources.jsonl' and index['restorePath']=='Evidence/Archive/INDEX.json','unexpected destination')
require(payload['uncompressedBytes']==132095485 and payload['uncompressedSHA256']=='86a0753c9efc4dd328869fcdea63b61419760ed2c806ba7ac81eb147adbcc9f6','unexpected original corpus')
require(payload['compressedBytes']==6286852 and payload['compressedSHA256']=='ae1c9ddd9ee6af41b2220c412c21918d536799f638c45df4f20295a6b016cb1e','unexpected compressed fixture')
require(index['sha256']=='c5d1f1e95c75323b82ee325f2f56be220e1ee1ccdd745678a725b699dec8b25a' and index['derivedFromOriginalSHA256']=='1cc7d74d76cd802145c99c160e115e31fd62f2dc3478f9ccbb169f66f3982169','unexpected index')
zpath=fixtures/'E18-K201.jsonl.gz';require(not zpath.is_symlink() and zpath.stat().st_size==6286852,'compressed fixture size/kind mismatch');compressed=zpath.read_bytes();require(sha(compressed)==payload['compressedSHA256'],'compressed fixture hash mismatch')
ipath=fixtures/'K201_O301_INDEX.json';require(not ipath.is_symlink() and ipath.stat().st_size<=4096,'fixture index size/kind');idx=ipath.read_bytes();require(len(idx)==index['bytes'] and sha(idx)==index['sha256'],'fixture index mismatch')
records=json.loads(idx)['files'];check=[r for r in records if r['path']==payload['restorePath']];require(len(records)==2 and len(check)==1 and check[0]['sha256']==payload['uncompressedSHA256'] and check[0]['bytes']==payload['uncompressedBytes'],'corpus/index mismatch')
target=root/payload['restorePath'];index_path=root/index['restorePath']
for path in [target,index_path]:
 require(path.resolve().is_relative_to(root),'destination escapes root')
 for part in [path,*path.parents]:
  if part==root:break
  require(not part.is_symlink(),'symbolic link in destination')
if index_path.exists():
 require(index_path.is_file() and index_path.stat().st_size in {len(idx),35269},'existing index differs; use a fresh root; no files changed')
 require(sha(index_path.read_bytes()) in {index['sha256'],index['derivedFromOriginalSHA256']},'existing index differs; use a fresh root; no files changed')
if target.exists():
 require(target.is_file() and target.stat().st_size==payload['uncompressedBytes'],'existing corpus differs; refused')
 h=hashlib.sha256()
 with target.open('rb') as f:
  for chunk in iter(lambda:f.read(1024*1024),b''):h.update(chunk)
 require(h.hexdigest()==payload['uncompressedSHA256'],'existing corpus hash differs; refused')
ancestor=root
while not ancestor.exists():ancestor=ancestor.parent
require(shutil.disk_usage(ancestor).free > 3*1024**3+payload['uncompressedBytes'],'insufficient 2 GiB floor, 1 GiB reserve and fixture headroom')
if not target.exists():
 target.parent.mkdir(parents=True,exist_ok=True);fd,temp=tempfile.mkstemp(prefix='.k201-',dir=target.parent)
 try:
  h=hashlib.sha256();count=0
  with os.fdopen(fd,'wb') as f, gzip.GzipFile(fileobj=__import__('io').BytesIO(compressed)) as z:
   while True:
    require(shutil.disk_usage(target.parent).free >= 2*1024**3,'storage stop floor reached')
    chunk=z.read(1024*1024)
    if not chunk:break
    count+=len(chunk);require(count<=payload['uncompressedBytes'],'corpus exceeds bound');h.update(chunk);f.write(chunk)
   f.flush();os.fsync(f.fileno())
  require(count==payload['uncompressedBytes'] and h.hexdigest()==payload['uncompressedSHA256'],'decompressed corpus mismatch')
  os.chmod(temp,0o644);os.link(temp,target)
 finally:
  if os.path.exists(temp):os.unlink(temp)
if not index_path.exists():
 index_path.parent.mkdir(parents=True,exist_ok=True)
 with index_path.open('xb') as f:f.write(idx)
print(json.dumps({'result':'verified and restored','root':str(root),'corpusSHA256':payload['uncompressedSHA256'],'indexScope':'two-record fixture index unless exact historical full index exists','otherHistoricalInputs':'not restored'},indent=2))
