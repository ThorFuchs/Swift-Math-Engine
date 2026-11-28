#!/usr/bin/env python3
"""Independently reconcile two downloaded SM01-Q artifacts with a trusted source tuple."""
import hashlib, json, re, sys
from pathlib import Path

if len(sys.argv) != 5:
    raise SystemExit('usage: join.py LINUX_DIR MACOS_DIR COMMIT TREE')
linux, mac, commit, tree = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3], sys.argv[4]
root = Path(__file__).resolve().parents[2]
plan = json.loads((root / 'Scripts/SM01/plan.json').read_text())
assert re.fullmatch(r'[0-9a-f]{40}', commit) and re.fullmatch(r'[0-9a-f]{40}', tree)
assert linux.resolve() != mac.resolve()
required = {'dump','resolve','graph','build','discover','test','binpath','symbols','client-build','client-resolve','client-run','client-graph','client-checkout','client-binpath','client-linked','client-symbols','source-before','source-after','tracked-diff','validate'}

def verify(path, platform, provider):
    hashes = {}
    for line in (path / 'SHA256SUMS').read_text().splitlines():
        digest, name = line.split(None, 1)
        assert re.fullmatch(r'[0-9a-f]{64}', digest)
        name = name.strip().removeprefix('*').removeprefix('./')
        target = path / name
        assert name not in hashes and not target.is_symlink() and target.resolve().is_relative_to(path.resolve()) and target.is_file()
        assert hashlib.sha256(target.read_bytes()).hexdigest() == digest, name
        hashes[name] = digest
    assert set(hashes) == {str(p.relative_to(path)) for p in path.rglob('*') if p.is_file() and p.name != 'SHA256SUMS'}
    assert (path/'overall.exit').read_text().strip() == '0'
    for s in required:
        assert (path/(s+'.exit')).read_text().strip() == '0', s
        assert s+'.command' in hashes and s+'.log' in hashes
    env = (path/'environment.log').read_text()
    assert f'commit={commit}\n' in env and f'tree={tree}\n' in env and f'github_sha={commit} ' in env
    assert not (path/'source-before.log').read_text().strip() and not (path/'source-after.log').read_text().strip() and not (path/'tracked-diff.log').read_text().strip()
    assert (path/'Package.resolved.before').read_bytes() == (path/'Package.resolved.after').read_bytes() == (root/'Package.resolved').read_bytes()
    assert (path/'client-checkout.log').read_text().strip() == commit
    assert 'SM01_CLIENT match=true changed=false malformed=typed-rejection' in (path/'client-run.log').read_text()
    obs = json.loads((path/'observations.json').read_text())
    assert obs['schema'] == 'SM01-Q.observations.v1' and obs['platform'] == platform and obs['revision'] == commit and obs['provider'] == provider
    assert obs['directCryptoKit'] is (platform == 'macos') and obs['vectors'] == plan['vectors']
    for key in ('discovered','executed','passed'): assert obs[key] == sorted(plan['tests'])
    assert obs['skipped'] == [] and obs['clientPinOrigins'] == 'matched'
    log = (path/'test.log').read_text()
    found = re.findall(r'SM01_VECTOR id=(\S+) provider=(.*?) bytes=([0-9a-f:]+) hex=([0-9a-f]{64})', log)
    assert len(found) == 7 and len({x[0] for x in found}) == 7
    for case, prov, raw, hexdigest in found:
        assert prov == provider and raw.replace(':','') == hexdigest == plan['vectors'][case] and len(raw.split(':')) == 32
    if platform == 'macos':
        direct = re.findall(r'SM01_DIRECT id=(\S+) provider=CryptoKit bytes=([0-9a-f:]+) hex=([0-9a-f]{64})', log)
        assert len(direct) == 7 and {i: h for i, _, h in direct} == plan['vectors']
        assert all(raw.replace(':','') == h and len(raw.split(':')) == 32 for _, raw, h in direct)
    symbols = json.loads((path/'symbols/SwiftMathBootstrap.symbols.json').read_text())['symbols']
    declarations = ''.join(f['spelling'] for symbol in symbols for f in symbol.get('declarationFragments', []))
    assert 'CryptoKit' not in declarations and 'Crypto.' not in declarations and all(x in declarations for x in ('matches', 'UInt8', 'String'))
    objects = (path/'client-objects.list').read_text()
    linked = (path/'client-linked.log').read_text()
    symbol_log = (path/'client-symbols.log').read_text()
    targets = ('CCryptoBoringSSL','CryptoBoringWrapper','CXKCP','CXKCPShims','Crypto')
    if platform == 'linux':
        assert all('/'+name+'.build/' in objects or '/'+name+'-t.build/' in objects for name in targets)
        assert 'CCryptoBoringSSL_' in symbol_log and '$s6Crypto' in symbol_log
    else:
        assert '/System/Library/Frameworks/CryptoKit.framework/' in linked
        assert not any('/'+name+'.build/' in objects or '/'+name+'-t.build/' in objects for name in targets) and 'CCryptoBoringSSL_' not in symbol_log
    pins = json.loads((path/'client-Package.resolved').read_text())['pins']
    byid = {p['identity']: p for p in pins}
    assert len(byid) == len(pins) == 3
    for ident, url, version, rev in [
        ('swift-crypto','https://github.com/apple/swift-crypto.git','5.2.0','b0b1963823fe828065ef49c09c8c9489f43cf7be'),
        ('swift-asn1','https://github.com/apple/swift-asn1.git','1.7.5','97fd57437fc94cfa6b62f2b8f84c50f433534e17'),
        ('swift-math-engine','https://github.com/ThorFuchs/Swift-Math-Engine.git',None,commit)]:
        p = byid[ident]; assert p['kind']=='remoteSourceControl' and p['location']==url and p['state']['revision']==rev
        if version: assert p['state']['version']==version
    return {'platform': platform, 'manifestSHA256': hashlib.sha256((path/'SHA256SUMS').read_bytes()).hexdigest(), 'members':len(hashes), 'testLogSHA256':hashes['test.log'], 'clientLogSHA256':hashes['client-run.log'], 'environmentSHA256':hashes['environment.log']}

left=verify(linux,'linux','Swift Crypto')
right=verify(mac,'macos','CryptoKit')
result={'schema':'SM01-Q.join.v1','commit':commit,'tree':tree,'planSHA256':hashlib.sha256((root/'Scripts/SM01/plan.json').read_bytes()).hexdigest(), 'vectors':plan['vectors'],'tests':sorted(plan['tests']),'linux':left,'macos':right,'result':'matched'}
print(json.dumps(result,sort_keys=True,indent=2))
