#!/usr/bin/env python3
"""Restore exact finite MathML test inputs without overwriting existing files."""
import argparse,gzip,hashlib,io,json,os,shutil,tarfile,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
MANIFEST_SHA='3b29f67a09b2234c37677d4ebf4c53f913970ef6241522cfb56b6e7965908906'
FLOOR=2*1024**3;RESERVE=1024**3

def sha(data):return hashlib.sha256(data).hexdigest()
def require(value,reason):
 if not value:raise ValueError(reason)
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--root',type=Path,default=ROOT);p.add_argument('--fixture-dir',type=Path,default=ROOT/'Tests/Fixtures/RC1');a=p.parse_args()
 root=a.root.resolve();fixtures=a.fixture_dir.resolve();mp=fixtures/'MATHML_READERS_MANIFEST.json'
 require(mp.is_file() and not mp.is_symlink(),'missing manifest');raw=mp.read_bytes();require(sha(raw)==MANIFEST_SHA,'manifest hash mismatch');m=json.loads(raw)
 require(m['kind']=='RC1.S0.MathMLReaders.v1' and len(m['members'])==243,'unexpected manifest membership')
 archive=fixtures/m['archive'];require(archive.parent==fixtures and archive.is_file() and not archive.is_symlink(),'invalid archive path');z=archive.read_bytes()
 require(len(z)==m['archiveBytes'] and sha(z)==m['archiveSHA256'],'archive identity mismatch')
 with gzip.GzipFile(fileobj=io.BytesIO(z)) as f:tarbytes=f.read(m['uncompressedTarBytes']+1)
 require(len(tarbytes)==m['uncompressedTarBytes'],'tar decompression bound mismatch')
 expected={row['path']:row for row in m['members']};require(len(expected)==243,'duplicate manifest paths');pending=[]
 with tarfile.open(fileobj=io.BytesIO(tarbytes),mode='r:') as tar:
  members=tar.getmembers();require(len(members)==len(expected) and len({x.name for x in members})==len(members),'tar membership mismatch')
  for member in members:
   row=expected.get(member.name);rel=Path(member.name)
   require(row is not None and member.isfile() and not rel.is_absolute() and '..' not in rel.parts and rel.parts[0] in ('Evidence','Research'),'unsafe archive member')
   require(member.size==row['bytes'],'archive member size mismatch');stream=tar.extractfile(member);require(stream is not None,'missing member');data=stream.read(row['bytes']+1)
   require(len(data)==row['bytes'] and sha(data)==row['sha256'],'archive member hash mismatch')
   target=root/rel;require(target.resolve().is_relative_to(root),'destination escapes root')
   for part in [target,*target.parents]:
    if part==root:break
    require(not part.is_symlink(),'symbolic link in destination')
   if target.exists():require(target.is_file() and target.stat().st_size==row['bytes'] and sha(target.read_bytes())==row['sha256'],'existing destination differs: '+str(rel))
   else:pending.append((target,data))
 ancestor=root
 while not ancestor.exists():ancestor=ancestor.parent
 require(shutil.disk_usage(ancestor).free>FLOOR+RESERVE+sum(len(data) for _,data in pending),'insufficient floor, reserve and fixture headroom')
 root.mkdir(parents=True,exist_ok=True)
 with tempfile.TemporaryDirectory(prefix='.rc1-mathml-',dir=root) as temp:
  staged=[]
  for n,(target,data) in enumerate(pending):
   require(shutil.disk_usage(root).free>=FLOOR,'storage stop floor reached')
   stage=Path(temp)/str(n)
   with stage.open('xb') as f:f.write(data);f.flush();os.fsync(f.fileno())
   os.chmod(stage,0o644);staged.append((stage,target))
  for stage,target in staged:target.parent.mkdir(parents=True,exist_ok=True);os.link(stage,target)
 print(json.dumps({'result':'verified and restored','root':str(root),'members':len(expected),'newFiles':len(pending),'manifestSHA256':MANIFEST_SHA,'scope':'Only inputs required by named historical MathML tests; other evidence remains external.'},indent=2))
if __name__=='__main__':main()
