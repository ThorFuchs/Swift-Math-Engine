#!/usr/bin/env python3
"""Bounded cancellation admission witness against an exact unmodified parent."""
import hashlib,json,os,pathlib,re,subprocess,sys,time
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
EVENTS=['barrier-arrived','cancellation-requested','cancellation-observed-in-task','release-requested','barrier-released','engine-refused-cancelled','destination-preserved','owner-cleanup-verified','same-engine-recovered']
def validate(log):
 text=log.read_text(errors='replace')
 found=[json.loads(x) for x in re.findall(r'^SM0242_CANCEL_ADMISSION (\{[^\n]*\})$',text,re.M)]
 timeout=[json.loads(x) for x in re.findall(r'^SM0242_CANCEL_TIMEOUT_CONTROL (\{[^\n]*\})$',text,re.M)]
 assert len(found)==2 and {x['format'] for x in found}=={'pdf','mathml'} and len(timeout)==1
 assert timeout[0]=={'events':['barrier-arrived','barrier-timeout'],'result':'invalidated'}
 for x in found:
  assert x['events']==EVENTS and x['barrierTimedOut'] is False and x['destinationPreserved'] is True and x['sameEngineRecovery'] is True and x['recoveryBytes']>0
  assert x['ownerClosesBeforeRecovery']==([True] if x['format']=='pdf' else [])
  assert x['ownerClosesAfterRecovery']==([True,True] if x['format']=='pdf' else [])
 for name in ('admissionCancellationDeliveryAndSameEngineRecovery','admissionCancellationTimeoutInvalidatesWitness'):
  assert len(re.findall(r'Test '+name+r'\(\) started',text))==1
  assert len(re.findall(r'Test '+name+r'\(\) passed',text))==1
  assert not re.search(r'Test '+name+r'\(\) (?:failed|skipped)',text)
 assert re.search(r'Test run with 2 tests .* passed',text)
 return {'records':sorted(found,key=lambda x:x['format']),'timeoutControl':timeout[0]}
if len(sys.argv)==3 and sys.argv[1]=='--validate-only':
 print(json.dumps(validate(pathlib.Path(sys.argv[2])),sort_keys=True));sys.exit(0)
repo=pathlib.Path(os.environ['GITHUB_WORKSPACE']);out=pathlib.Path(os.environ['RUNNER_TEMP'])/'sm0242-cancellation-evidence';out.mkdir()
candidate=os.environ['SM0242_CANDIDATE'];tree=os.environ['SM0242_TREE'];diagnostic=os.environ['GITHUB_SHA']
overlay='Tests/RhoeMathHeadlessTests/CancellationAdmissionWitness.swift';source='Qualification/SM02.4.2/CancellationAdmissionWitness.swift';script='Qualification/SM02.4.2/run_cancellation.py';workflow='.github/workflows/sm0242-cancellation-admission.yml'
def command(name,args,timeout=120):
 (out/(name+'.command.json')).write_text(json.dumps(args)+'\n')
 try:
  with (out/(name+'.log')).open('wb') as f:r=subprocess.run(args,cwd=repo,stdout=f,stderr=subprocess.STDOUT,timeout=timeout)
  code=r.returncode
 except subprocess.TimeoutExpired:code=124
 (out/(name+'.exit')).write_text(str(code)+'\n')
 if code:raise RuntimeError(name+' failed: '+str(code))
def output(args):return subprocess.check_output(args,cwd=repo,text=True).strip()
witness=(repo/source).read_bytes()
assert output(['git','rev-parse','HEAD'])==diagnostic and output(['git','rev-parse','HEAD^'])==candidate and output(['git','rev-parse',candidate+'^{tree}'])==tree
changed=output(['git','diff','--name-only',candidate,diagnostic]).splitlines()
assert sorted(changed)==sorted([workflow,source,script]),changed
(out/'diagnostic-bridge.json').write_text(json.dumps({'diagnosticCommit':diagnostic,'candidate':candidate,'candidateTree':tree,'changedPaths':sorted(changed),'witnessSHA256':hashlib.sha256(witness).hexdigest()},sort_keys=True,indent=2)+'\n')
(out/'environment.log').write_text('candidate='+candidate+'\ntree='+tree+'\ndiagnostic='+diagnostic+'\nrun_id='+os.environ.get('GITHUB_RUN_ID','')+'\nrunner_os='+os.environ.get('RUNNER_OS','')+'\nrunner_arch='+os.environ.get('RUNNER_ARCH','')+'\nimage_os='+os.environ.get('ImageOS','')+'\nimage_version='+os.environ.get('ImageVersion','')+'\n'+output(['swift','--version'])+'\n'+output(['sw_vers'])+'\n'+output(['xcodebuild','-version'])+'\nsdk='+output(['xcrun','--show-sdk-version'])+'\n')
(out/'witness.swift').write_bytes(witness)
assert not output(['git','status','--porcelain','--untracked-files=all'])
command('checkout',['git','checkout','--detach',candidate])
assert output(['git','rev-parse','HEAD'])==candidate and output(['git','rev-parse','HEAD^{tree}'])==tree and not output(['git','status','--porcelain','--untracked-files=all'])
(out/'source-before.log').write_text(output(['git','status','--porcelain','--untracked-files=all'])+'\n')
lock=repo/'Package.resolved';before=lock.read_bytes();(out/'Package.resolved.before').write_bytes(before)
p=repo/overlay;assert not p.exists();p.write_bytes(witness)
assert output(['git','status','--porcelain','--untracked-files=all'])=='?? '+overlay
try:
 command('test',['swift','test','--scratch-path',str(pathlib.Path(os.environ['RUNNER_TEMP'])/'sm0242-cancellation-build'),'--jobs','2','--filter','admissionCancellation'],timeout=900)
 report=validate(out/'test.log')
 assert lock.read_bytes()==before
finally:
 p.unlink()
 (out/'source-after.log').write_text(output(['git','status','--porcelain','--untracked-files=all'])+'\n')
 (out/'Package.resolved.after').write_bytes(lock.read_bytes())
assert not output(['git','status','--porcelain','--untracked-files=all']) and lock.read_bytes()==before
report.update({'schema':'SM02.4.2.cancellation-admission.v1','result':'verified','candidate':candidate,'tree':tree,'diagnosticCommit':diagnostic,'runID':os.environ.get('GITHUB_RUN_ID',''),'testLogSHA256':sha(out/'test.log'),'witnessSHA256':hashlib.sha256(witness).hexdigest(),'scope':'Actual cancellation state observed within the blocked render task before release; original source and tests unchanged; timeout invalidates witness.'})
(out/'witness-report.json').write_text(json.dumps(report,sort_keys=True,indent=2)+'\n')
print('verified PDF and MathML cancellation, owner cleanup, destination and recovery; timeout invalidated')
