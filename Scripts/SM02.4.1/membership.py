#!/usr/bin/env python3
"""Capture discovered and observed test membership and baseline digest observations."""
import collections, hashlib, json, pathlib, re, sys, xml.etree.ElementTree as ET
out=pathlib.Path(sys.argv[1]); platform=sys.argv[2]
discovery=(out/'discover.log').read_text(); log=(out/'test.log').read_text()
listed_all=[x for x in discovery.splitlines() if re.fullmatch(r'\w+\.(?:\w+/(?:test\w+|\w+\(\))|\w+\(\))',x)]
additional=json.loads(pathlib.Path('Docs/SM02.4.1/TestAdditions.json').read_text());deferred=additional['deferredMacOS'] if platform=='macos' else []
assert len(deferred)==(1 if platform=='macos' else 0) and set(deferred)<=set(listed_all)
listed=[x for x in listed_all if x not in deferred]
methods={}
for full in listed:
 name=(full.rsplit('/',1)[-1] if '/' in full else full.rsplit('.',1)[-1]).removesuffix('()')
 assert name not in methods, ('ambiguous test method',name)
 methods[name]=full
assert listed and len(listed)==len(set(listed))
plan=json.loads(pathlib.Path('Docs/SM02.2/TestPlan.json').read_text())
additions=json.loads(pathlib.Path('Docs/SM02.3.0/TestAdditions.json').read_text()); font=json.loads(pathlib.Path('Docs/SM02.3.1/TestAdditions.json').read_text()); assert len(additions)==len(set(additions))==5 and len(font)==len(set(font))==92 and not (set(additions)|set(font))&set(plan[platform]) and not set(additions)&set(font); extra=json.loads(pathlib.Path('Docs/SM02.3.2/TestAdditions.json').read_text())[platform]; assert len(extra)==len(set(extra)) and not set(extra)&set(plan[platform]+additions+font); extra2=additional[platform];assert len(extra2)==len(set(extra2)) and not set(extra2)&set(plan[platform]+additions+font+extra);plan[platform]=sorted(plan[platform]+additions+font+extra+extra2)
assert sorted(listed)==plan[platform], ('discovered membership differs from frozen plan', sorted(set(listed)-set(plan[platform])), sorted(set(plan[platform])-set(listed)))
def find(word):
 return re.findall(r'Test Case [^\n]*?(test[A-Za-z0-9_]+)[^\n]* '+word,log)+re.findall(r'Test ([A-Za-z0-9_]+)\(\) '+word,log)
raw={k:find(k) for k in ('started','passed','failed','skipped')}
for kind, names in raw.items():
 assert len(names)==len(set(names)), (kind,'duplicate test outcome')
 assert set(names)<=methods.keys(), (kind,'unrecognized tests',sorted(set(names)-methods.keys()))
started,logged_passed,failed,skipped=(set(raw[k]) for k in ('started','passed','failed','skipped'))
swift_methods={name for name,full in methods.items() if full.endswith('()')}
xunit=out/'test-results-swift-testing.xml'
cases=list(ET.parse(xunit).iter('testcase'))
xml_names=[];xml_passed=set();xml_failed=set();xml_skipped=set()
for case in cases:
 name=case.attrib['name'].removesuffix('()');xml_names.append(name)
 assert name in swift_methods, ('unrecognized structured test',name)
 if case.find('failure') is not None or case.find('error') is not None:xml_failed.add(name)
 elif case.find('skipped') is not None:xml_skipped.add(name)
 else:xml_passed.add(name)
assert len(xml_names)==len(set(xml_names)) and set(xml_names)==swift_methods, ('structured Swift Testing membership differs',sorted(swift_methods-set(xml_names)),sorted(set(xml_names)-swift_methods))
assert logged_passed&swift_methods<=xml_passed and not xml_failed and not xml_skipped
passed=logged_passed|xml_passed;failed|=xml_failed;skipped|=xml_skipped
expected_skip={'testCrashIsolatedMacroPilotWorker'} if platform=='macos' else set()
assert skipped==expected_skip, ('unexpected skipped membership', sorted(skipped))
assert not failed and started==set(methods) and passed|skipped==started and not (passed&skipped), ('membership mismatch',sorted(set(methods)-started),sorted(failed))
def names(values):return sorted(methods[n] for n in values)
registry=re.findall(r'SM02_REGISTRY id=(\S+) bytes=(\d+) sha256=([0-9a-f]{64})',log)
oracle=json.loads(pathlib.Path('Docs/SM02.1/RegistryOracle.json').read_text())['cases']
assert len(registry)==len({r[0] for r in registry})==24
assert {k:{'bytes':int(n),'sha256':h} for k,n,h in registry}==oracle
vectors=json.loads(pathlib.Path('Scripts/SM01/plan.json').read_text())['vectors']
seen=re.findall(r'SM01_VECTOR id=(\S+) provider=(.*?) bytes=([0-9a-f:]+) hex=([0-9a-f]{64})',log)
assert len(seen)==7 and len({r[0] for r in seen})==7
for k,provider,rawbytes,digest in seen:
 assert provider==('Swift Crypto' if platform=='linux' else 'CryptoKit') and len(rawbytes.split(':'))==32 and rawbytes.replace(':','')==digest==vectors[k]
if platform=='macos':
 direct=re.findall(r'SM01_DIRECT id=(\S+) provider=CryptoKit bytes=([0-9a-f:]+) hex=([0-9a-f]{64})',log)
 assert len(direct)==7 and {k:h for k,_,h in direct}==vectors and all(raw.replace(':','')==h and len(raw.split(':'))==32 for _,raw,h in direct)
report={'platform':platform,'discoveredAll':sorted(listed_all),'deferred':deferred,'discovered':sorted(listed),'executed':names(started),'passed':names(passed),'failed':names(failed),'skipped':names(skipped),'registry':oracle,'bootstrapVectors':vectors,'swiftTestingStructuredSHA256':hashlib.sha256(xunit.read_bytes()).hexdigest(),'passedWithoutTextCompletion':names(xml_passed-logged_passed)}
(out/'membership.json').write_text(json.dumps(report,indent=2,sort_keys=True)+'\n')
print('discovered',len(listed),'executed',len(started),'passed',len(passed),'skipped',len(skipped),'registry',len(registry),'vectors',len(seen))
