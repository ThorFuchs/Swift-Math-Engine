#!/usr/bin/env python3
"""Capture discovered and observed test membership and baseline digest observations."""
import collections, hashlib, json, pathlib, re, sys, xml.etree.ElementTree as ET
out=pathlib.Path(sys.argv[1]); platform=sys.argv[2]
discovery=(out/'discover.log').read_text(); log=(out/'test.log').read_text()
listed_all=[x for x in discovery.splitlines() if re.fullmatch(r'\w+\.(?:\w+/(?:test\w+|\w+\(\))|\w+\(\))',x)]
additional=json.loads(pathlib.Path('Docs/SM02.4.1/TestAdditions.json').read_text());deferred=additional['deferredMacOS'] if platform=='macos' else []
assert len(deferred)==(1 if platform=='macos' else 0) and set(deferred)<=set(listed_all)
listed=[x for x in listed_all if x not in deferred]
xctests={x for x in listed if not x.endswith('()')};swift={x for x in listed if x.endswith('()')};xm={};xmshort={};sm={}
for x in xctests:
 prefix,name=x.rsplit('/',1);xm[prefix,name]=x;key=(prefix.rsplit('.',1)[-1],name);assert key not in xmshort,key;xmshort[key]=x
for x in swift:
 name=x.rsplit('/',1)[-1].removesuffix('()').rsplit('.',1)[-1];assert name not in sm,name;sm[name]=x
assert listed and len(listed)==len(set(listed))
plan=json.loads(pathlib.Path('Docs/SM02.2/TestPlan.json').read_text())
additions=json.loads(pathlib.Path('Docs/SM02.3.0/TestAdditions.json').read_text());font=json.loads(pathlib.Path('Docs/SM02.3.1/TestAdditions.json').read_text());extra=json.loads(pathlib.Path('Docs/SM02.3.2/TestAdditions.json').read_text())[platform];extra2=additional[platform];render=json.loads(pathlib.Path('Docs/SM02.4.2/TestAdditions.json').read_text());extra3=render[platform]
assert len(additions)==5 and len(font)==92 and len(extra3)==len(set(extra3))
ui=json.loads(pathlib.Path("Docs/SM02.4.3/TestAdditions.json").read_text())[platform];assert len(ui)==(3 if platform=="macos" else 0) and len(ui)==len(set(ui))
all_planned=plan[platform]+additions+font+extra+extra2+extra3+ui
assert len(all_planned)==len(set(all_planned)) and sorted(listed)==sorted(all_planned), ('discovered membership differs',sorted(set(listed)-set(all_planned)),sorted(set(all_planned)-set(listed)))
raw=collections.defaultdict(list)
mac=re.compile(r"Test Case '-\[([\w.]+) (test\w+)\]' (started|passed|failed|skipped)\b")
linux=re.compile(r"Test Case '([\w.]+)\.(test\w+)' (started|passed|failed|skipped)\b")
for match in (mac if platform=='macos' else linux).finditer(log):
 cls,name,status=match.groups();full=xm.get((cls,name)) or xmshort.get((cls.rsplit('.',1)[-1],name));assert full,(cls,name,status);raw[status].append(full)
for match in re.finditer(r'Test (\w+)\(\) (started|passed|failed|skipped)\b',log):
 name,status=match.groups();assert name in sm,(name,status);raw[status].append(sm[name])
for kind,values in raw.items():assert len(values)==len(set(values)),(kind,'duplicate test outcome')
started,logged_passed,failed,skipped=(set(raw[k]) for k in ('started','passed','failed','skipped'))
xunit=out/'test-results-swift-testing.xml';cases=list(ET.parse(xunit).iter('testcase'));xml_names=[];xml_passed=set();xml_failed=set();xml_skipped=set()
for case in cases:
 name=case.attrib['name'].removesuffix('()');xml_names.append(name);assert name in sm,('unrecognized structured test',name);full=sm[name]
 if case.find('failure') is not None or case.find('error') is not None:xml_failed.add(full)
 elif case.find('skipped') is not None:xml_skipped.add(full)
 else:xml_passed.add(full)
assert len(xml_names)==len(set(xml_names)) and set(xml_names)==set(sm),('structured Swift Testing membership differs',sorted(set(sm)-set(xml_names)),sorted(set(xml_names)-set(sm)))
assert logged_passed&swift<=xml_passed and not xml_failed and not xml_skipped
passed=logged_passed|xml_passed;failed|=xml_failed;skipped|=xml_skipped
expected_skip=set(render['expectedSkippedMacOS']) if platform=='macos' else set()
assert skipped==expected_skip,('unexpected skipped membership',sorted(skipped),sorted(expected_skip))
assert not failed and started==set(listed) and passed|skipped==started and not (passed&skipped),('membership mismatch',sorted(set(listed)-started),sorted(failed))
def names(values):return sorted(values)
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
