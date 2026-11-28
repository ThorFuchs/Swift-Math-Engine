#!/usr/bin/env python3
"""Restore the byte-exact, bounded O301 regression input; never overwrite data."""
import argparse,gzip,hashlib,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--root',type=Path,default=ROOT,help='Checkout or empty fixture root');p.add_argument('--fixture-dir',type=Path,default=ROOT/'Tests/Fixtures/RC1');a=p.parse_args();root=a.root.resolve();fixtures=a.fixture_dir.resolve()
manifest=json.loads((fixtures/'O301_MANIFEST.json').read_bytes());payload=manifest['payload'];index=manifest['index']
def sha(b):return hashlib.sha256(b).hexdigest()
def require(c,msg):
 if not c:raise ValueError(msg)
require(manifest['kind']=='RC1.S0.O301PortableOriginal.v1','unexpected fixture manifest')
require(payload['restorePath']=='Evidence/Admission/E19/O301/sources.jsonl' and index['restorePath']=='Evidence/Archive/INDEX.json','unexpected restore destinations')
require(payload['uncompressedBytes']==7418322 and payload['uncompressedSHA256']=='4136bd6d7cf5259cbf80e9c90c564e1313a8eb08e6c80fc57809fd3ae4c32b88','unexpected original corpus identity')
require(payload['compressedBytes']==315443 and payload['compressedSHA256']=='d0687b4ed338bd82c7f45bbd0a0104125cfaef6e41115112fa9d80c49888c610','unexpected compressed fixture identity')
require(index['sha256']=='140b864d7822afa0ecc4310fed6d90b56367a90e5837e3b919edaa22090dbaf2' and index['derivedFromOriginalSHA256']=='1cc7d74d76cd802145c99c160e115e31fd62f2dc3478f9ccbb169f66f3982169','unexpected fixture index identity')
require((fixtures/'E19-O301.jsonl.gz').stat().st_size==315443,'compressed fixture size mismatch')
compressed=(fixtures/'E19-O301.jsonl.gz').read_bytes();require(len(compressed)==payload['compressedBytes'] and sha(compressed)==payload['compressedSHA256'],'compressed fixture mismatch')
with gzip.GzipFile(fileobj=__import__('io').BytesIO(compressed)) as z: data=z.read(payload['uncompressedBytes']+1)
require(len(data)==payload['uncompressedBytes'] and sha(data)==payload['uncompressedSHA256'],'uncompressed fixture mismatch')
require((fixtures/'O301_INDEX.json').stat().st_size<=4096,'fixture index too large')
index_data=(fixtures/'O301_INDEX.json').read_bytes();require(len(index_data)==index['bytes'] and sha(index_data)==index['sha256'],'historical index mismatch')
records=json.loads(index_data)['files']; matches=[r for r in records if r['path']==payload['restorePath']];require(len(matches)==1 and matches[0]['sha256']==payload['uncompressedSHA256'] and matches[0]['bytes']==len(data),'index corpus identity mismatch')
files=[(root/index['restorePath'],index_data),(root/payload['restorePath'],data)]
for path,expected in files:
 require(path.resolve().is_relative_to(root),'destination escapes root')
 for component in [path,*path.parents]:
  if component==root:break
  require(not component.is_symlink(),'symbolic link in destination')
 if path.exists():
  require(path.is_file(),'destination is not a regular file')
  allowed_sizes={len(expected),946,35269} if path==root/index['restorePath'] else {len(expected)}
  require(path.stat().st_size in allowed_sizes,'existing destination size differs; refused: '+str(path))
  present=path.read_bytes()
  valid=(present==expected or (path==root/index['restorePath'] and sha(present) in {index['derivedFromOriginalSHA256'],'c5d1f1e95c75323b82ee325f2f56be220e1ee1ccdd745678a725b699dec8b25a'}))
  require(valid,'existing destination differs; refused: '+str(path))
for path,content in files:
 if not path.exists():
  path.parent.mkdir(parents=True,exist_ok=True)
  with path.open('xb') as f:f.write(content)
print(json.dumps({'result':'verified and restored','root':str(root),'files':[str(p.relative_to(root)) for p,_ in files],'originalCorpusSHA256':sha(data),'indexScope':'one-record or K201/O301 derived fixture unless exact original index already exists','historicalOtherInputs':'not restored'},indent=2))
