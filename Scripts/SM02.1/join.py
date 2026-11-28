#!/usr/bin/env python3
"""Reconcile independent hosted SM02.1 archives against trusted commit/tree and frozen plans."""
import hashlib,json,re,sys
from pathlib import Path
if len(sys.argv)!=5: raise SystemExit('usage: join.py LINUX_DIR MACOS_DIR COMMIT TREE')
linux,mac,commit,tree=Path(sys.argv[1]),Path(sys.argv[2]),sys.argv[3],sys.argv[4]
root=Path(__file__).resolve().parents[2]
assert re.fullmatch('[0-9a-f]{40}',commit) and re.fullmatch('[0-9a-f]{40}',tree) and linux.resolve()!=mac.resolve()
plan=json.loads((root/'Docs/SM02.1/TestPlan.json').read_text())['tests']
oracle=json.loads((root/'Docs/SM02.1/RegistryOracle.json').read_text())['cases']
vectors=json.loads((root/'Scripts/SM01/plan.json').read_text())['vectors']
required={'source-before','imported-files','dump','resolve','graph','build','discover','test','client-build','client-resolve','client-run','client-graph','client-checkout','source-after','tracked-diff','validate'}
def verify(path,platform):
 hashes={}
 for line in (path/'SHA256SUMS').read_text().splitlines():
  digest,name=line.split(None,1);name=name.strip().removeprefix('*').removeprefix('./');target=path/name
  assert re.fullmatch('[0-9a-f]{64}',digest) and name not in hashes and target.is_file() and not target.is_symlink() and target.resolve().is_relative_to(path.resolve())
  assert hashlib.sha256(target.read_bytes()).hexdigest()==digest,name;hashes[name]=digest
 assert set(hashes)=={str(p.relative_to(path)) for p in path.rglob('*') if p.is_file() and p.name!='SHA256SUMS'}
 assert (path/'overall.exit').read_text().strip()=='0'
 for stage in required:
  assert (path/(stage+'.exit')).read_text().strip()=='0',stage
  assert stage+'.log' in hashes and stage+'.command' in hashes
 env=(path/'environment.log').read_text()
 assert f'commit={commit}\n' in env and f'tree={tree}\n' in env and f'github_sha={commit}\n' in env
 assert not any((path/(x+'.log')).read_text().strip() for x in ('source-before','source-after','tracked-diff'))
 assert (path/'Package.resolved.before').read_bytes()==(path/'Package.resolved.after').read_bytes()==(root/'Package.resolved').read_bytes()
 assert (path/'client-checkout.log').read_text().strip()==commit
 assert 'verified 141 destination files' in (path/'imported-files.log').read_text()
 assert 'SM02_CLIENT bundle=verified notation=validated source=verified altered=rejected' in (path/'client-run.log').read_text()
 obs=json.loads((path/'observations.json').read_text())
 assert obs['schema']=='SM02.1.observations.v1' and obs['platform']==platform and obs['revision']==commit and obs['discovered']==sorted(plan) and obs['skipped']==[] and obs['registry']==oracle and obs['bootstrapVectors']==vectors and obs['clientPins']=='matched'
 names=sorted(x.rsplit('/',1)[-1] if '/' in x else x.rsplit('.',1)[-1].removesuffix('()') for x in plan)
 assert len(set(names))==len(names)==78 and obs['executed']==obs['passed']==names
 log=(path/'test.log').read_text()
 found=re.findall(r'SM02_REGISTRY id=(\S+) bytes=(\d+) sha256=([0-9a-f]{64})',log)
 assert len(found)==len({i for i,_,_ in found})==24 and {i:{'bytes':int(n),'sha256':h} for i,n,h in found}==oracle
 p='Swift Crypto' if platform=='linux' else 'CryptoKit'
 found=re.findall(r'SM01_VECTOR id=(\S+) provider=(.*?) bytes=([0-9a-f:]+) hex=([0-9a-f]{64})',log)
 assert len(found)==7 and len({i for i,_,_,_ in found})==7
 for i,provider,raw,h in found: assert provider==p and raw.replace(':','')==h==vectors[i] and len(raw.split(':'))==32
 if platform=='macos':
  direct=re.findall(r'SM01_DIRECT id=(\S+) provider=CryptoKit bytes=([0-9a-f:]+) hex=([0-9a-f]{64})',log)
  assert len(direct)==7 and {i:h for i,_,h in direct}==vectors and all(raw.replace(':','')==h and len(raw.split(':'))==32 for _,raw,h in direct)
 pins=json.loads((path/'client-Package.resolved').read_text())['pins'];d={p['identity']:p for p in pins};assert len(pins)==len(d)==3
 for ident,url,rev in [('swift-crypto','https://github.com/apple/swift-crypto.git','b0b1963823fe828065ef49c09c8c9489f43cf7be'),('swift-asn1','https://github.com/apple/swift-asn1.git','97fd57437fc94cfa6b62f2b8f84c50f433534e17'),('swift-math-engine','https://github.com/ThorFuchs/Swift-Math-Engine.git',commit)]:
  assert d[ident]['location']==url and d[ident]['state']['revision']==rev
 return {'platform':platform,'members':len(hashes),'indexSHA256':hashlib.sha256((path/'SHA256SUMS').read_bytes()).hexdigest(),'testLogSHA256':hashes['test.log'],'clientLogSHA256':hashes['client-run.log'],'environmentSHA256':hashes['environment.log']}
result={'schema':'SM02.1.join.v1','commit':commit,'tree':tree,'testCount':len(plan),'donorRegistryCases':len(oracle),'bootstrapVectors':len(vectors),'linux':verify(linux,'linux'),'macos':verify(mac,'macos'),'result':'matched'}
print(json.dumps(result,indent=2,sort_keys=True))
