#!/usr/bin/env python3
"""Join two disjoint raw Swift Testing reports without changing any outcomes."""
import pathlib,sys,xml.etree.ElementTree as ET
root=pathlib.Path(sys.argv[1]);name=sys.argv[2] if len(sys.argv)>2 else 'headlessCancellationAfterWorkClosesAndDoesNotPublish';destination=pathlib.Path(sys.argv[3]) if len(sys.argv)>3 else root/'test-results-swift-testing.xml'
assert (root/'test-main.exit').read_text().strip()=='0' and (root/'test-cancellation.exit').read_text().strip()=='0'
main=ET.parse(root/'test-main-swift-testing.xml').getroot();isolated=ET.parse(root/'test-cancellation-swift-testing.xml').getroot();assert main.tag==isolated.tag=='testsuites'
def cases(tree):
 result={}
 for x in tree.iter('testcase'):
  n=x.attrib['name'].removesuffix('()');assert n not in result,n
  result[n]=('failed' if x.find('failure') is not None or x.find('error') is not None else 'skipped' if x.find('skipped') is not None else 'passed')
 return result
m,i=cases(main),cases(isolated);assert name not in m and set(i)=={name} and i[name]=='passed' and not set(m)&set(i);assert all(x=='passed' for x in m.values())
def inner(path):
 raw=path.read_bytes();opening=b'<testsuites>';closing=b'</testsuites>';assert raw.count(opening)==raw.count(closing)==1
 first=raw.index(opening)+len(opening);last=raw.index(closing);assert first<=last
 return raw[first:last]
# Preserve both original suites byte-for-byte; the outer wrapper is deterministic
# across Python versions and both original structured reports remain separate.
destination.write_bytes(b'<?xml version="1.0" encoding="UTF-8"?>\n<testsuites>'+inner(root/'test-main-swift-testing.xml')+inner(root/'test-cancellation-swift-testing.xml')+b'\n</testsuites>\n')
ET.parse(destination)
print('merged disjoint reports:',len(m),'main Swift Testing cases and one unchanged isolated cancellation case')
