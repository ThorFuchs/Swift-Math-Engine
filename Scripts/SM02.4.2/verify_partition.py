#!/usr/bin/env python3
"""Verify original cancellation test ran once and all other tests stayed in the main run."""
import hashlib,json,pathlib,re,shutil,subprocess,sys,tempfile,xml.etree.ElementTree as ET
root=pathlib.Path(sys.argv[1]);repo=pathlib.Path(__file__).resolve().parents[2];dest=pathlib.Path(sys.argv[2]) if len(sys.argv)>2 else root/'test-partition.json';name='headlessCancellationAfterWorkClosesAndDoesNotPublish'
for stage in ('test-main','test-cancellation','test-merge'):assert (root/(stage+'.exit')).read_text().strip()=='0'
main=(root/'test-main.log').read_text();isolated=(root/'test-cancellation.log').read_text();assert not re.search(r'Test '+name+r'\(\) (?:started|passed|failed|skipped)',main)
assert len(re.findall(r'Test '+name+r'\(\) started',isolated))==1 and len(re.findall(r'Test '+name+r'\(\) passed',isolated))==1 and not re.search(r'Test '+name+r'\(\) (?:failed|skipped)',isolated)
concurrent='headlessConcurrentRequestsUseIndependentOwners';assert len(re.findall(r'Test '+concurrent+r'\(\) started',main))==1 and len(re.findall(r'Test '+concurrent+r'\(\) passed',main))==1
match=re.search(r'S1 concurrent publication arrivals=(\d+), physicalThreads=(\d+), timedOut=(true|false)',main);assert match and int(match.group(1))==3 and int(match.group(2))>=2 and match.group(3)=='false'
events=re.findall(r'Test (headless\w+)\(\) (started|passed|failed|skipped)',main);first_done=next((i for i,x in enumerate(events) if x[1]!='started'),None);assert first_done is not None and len({x[0] for x in events[:first_done] if x[1]=='started'})>=2
assert '--skip' in (root/'test-main.command').read_text() and name in (root/'test-main.command').read_text() and '--filter' in (root/'test-cancellation.command').read_text() and name in (root/'test-cancellation.command').read_text()
expected=b'SM0242_PARTITION main-start\n'+(root/'test-main.log').read_bytes()+b'\nSM0242_PARTITION cancellation-start\n'+(root/'test-cancellation.log').read_bytes()+b'\nSM0242_PARTITION main-exit=0 cancellation-exit=0 merge-exit=0\n';assert (root/'test.log').read_bytes()==expected
with tempfile.TemporaryDirectory(prefix='sm0242-test-partition-') as directory:
 fresh=pathlib.Path(directory)/'merged.xml';subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.2/merge_test_evidence.py'),str(root),name,str(fresh)],cwd=repo,check=True,stdout=subprocess.DEVNULL);assert fresh.read_bytes()==(root/'test-results-swift-testing.xml').read_bytes()
controls={}
with tempfile.TemporaryDirectory(prefix='sm0242-test-partition-controls-') as directory:
 base=pathlib.Path(directory)
 for kind in ('duplicate','missing','failed'):
  trial=base/kind;trial.mkdir()
  for namefile in ('test-main.exit','test-cancellation.exit','test-main-swift-testing.xml','test-cancellation-swift-testing.xml'):shutil.copyfile(root/namefile,trial/namefile)
  if kind=='duplicate':
   tree=ET.parse(trial/'test-main-swift-testing.xml');suite=next(tree.getroot().iter('testsuite'));suite.append(ET.Element('testcase',{'name':name+'()'}));tree.write(trial/'test-main-swift-testing.xml',encoding='utf-8',xml_declaration=True)
  elif kind=='missing':
   tree=ET.parse(trial/'test-cancellation-swift-testing.xml')
   for suite in tree.getroot().iter('testsuite'):
    for child in list(suite):
     if child.tag=='testcase':suite.remove(child)
   tree.write(trial/'test-cancellation-swift-testing.xml',encoding='utf-8',xml_declaration=True)
  else:(trial/'test-cancellation.exit').write_text('1\n')
  result=subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.2/merge_test_evidence.py'),str(trial),name],cwd=repo,stdout=subprocess.PIPE,stderr=subprocess.STDOUT);assert result.returncode!=0,kind;controls[kind]='refused'
h=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();result={'schema':'SM02.4.2.test-partition.v1','result':'verified','mainLogSHA256':h(root/'test-main.log'),'isolatedLogSHA256':h(root/'test-cancellation.log'),'mainStructuredSHA256':h(root/'test-main-swift-testing.xml'),'isolatedStructuredSHA256':h(root/'test-cancellation-swift-testing.xml'),'joinedStructuredSHA256':h(root/'test-results-swift-testing.xml'),'isolatedOriginalMethod':name,'concurrentOriginalMethod':concurrent,'negativeControls':controls,'scope':'Original method and assertions unchanged; only this timing-sensitive test is isolated. All other tests retain their original scheduling.'};dest.write_text(json.dumps(result,sort_keys=True,indent=2)+'\n');print(json.dumps(result,sort_keys=True))
