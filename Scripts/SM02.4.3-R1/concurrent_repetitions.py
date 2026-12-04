#!/usr/bin/env python3
"""Run the unchanged concurrent-owner test three times under bounded supervision."""
import datetime,hashlib,json,os,pathlib,re,shlex,signal,subprocess,sys
repo=pathlib.Path(os.environ['GITHUB_WORKSPACE']);out=pathlib.Path(os.environ['RUNNER_TEMP'])/'sm0243-r1-concurrent';out.mkdir(parents=True,exist_ok=False)
test='headlessConcurrentRequestsUseIndependentOwners';status=0

def stage(name,args,seconds):
 (out/(name+'.command')).write_text(shlex.join(args)+'\n')
 with (out/(name+'.log')).open('wb') as log:
  process=subprocess.Popen(args,cwd=repo,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  try: code=process.wait(timeout=seconds); timed_out=False
  except subprocess.TimeoutExpired:
   timed_out=True;os.killpg(process.pid,signal.SIGTERM)
   try:process.wait(timeout=10)
   except subprocess.TimeoutExpired:os.killpg(process.pid,signal.SIGKILL);process.wait()
   code=124
 (out/(name+'.exit')).write_text(str(code)+'\n')
 print('SM0243_OWNER_STAGE',name,'exit='+str(code),'supervisorTimeout='+str(timed_out).lower(),flush=True)
 return code
try:
 with (out/'environment.log').open('w') as f:
  for args in (['git','rev-parse','HEAD','HEAD^{tree}'],['swift','--version'],['sw_vers'],['xcodebuild','-version'],['xcrun','--show-sdk-version'],['uname','-srm']):
   f.write('$ '+shlex.join(args)+'\n');f.flush();subprocess.run(args,cwd=repo,stdout=f,stderr=subprocess.STDOUT,check=True)
  f.write('github_sha='+os.environ['GITHUB_SHA']+'\nrun_id='+os.environ['GITHUB_RUN_ID']+'\nimage_version='+os.environ.get('ImageVersion','unknown')+'\n')
 before=subprocess.check_output(['git','status','--porcelain','--untracked-files=all'],cwd=repo);(out/'source-before.log').write_bytes(before);assert not before
 lock=(repo/'Package.resolved').read_bytes();(out/'Package.resolved.before').write_bytes(lock)
 assert stage('build',['swift','test','--jobs','2','list'],1200)==0
 rows=[]
 for i in range(1,4):
  name='repetition-'+str(i);code=stage(name,['swift','test','--skip-build','--jobs','2','--filter',test],300);log=(out/(name+'.log')).read_text(errors='replace')
  matches=re.findall(r'S1 concurrent publication arrivals=(\d+), physicalThreads=(\d+), timedOut=(true|false)',log)
  passed=len(re.findall(r'Test '+test+r'\(\) passed\b',log))==1
  row={'iteration':i,'exit':code,'witnesses':matches,'originalTestPassed':passed};rows.append(row)
  (out/'observations.json').write_text(json.dumps({'rows':rows},sort_keys=True,indent=2)+'\n')
  if code!=0 or not passed or len(matches)!=1 or int(matches[0][0])!=3 or int(matches[0][1])<2 or matches[0][2]!='false':
   raise RuntimeError('concurrent-owner repetition '+str(i)+' failed; further repetitions stopped')
 assert len(rows)==3
except BaseException as error:
 status=1;(out/'failure.log').write_text(type(error).__name__+': '+str(error)+'\n');print('SM0243_OWNER_FAILURE',type(error).__name__,str(error),flush=True)
finally:
 after=subprocess.run(['git','status','--porcelain','--untracked-files=all'],cwd=repo,stdout=subprocess.PIPE,check=False);(out/'source-after.log').write_bytes(after.stdout)
 current=(repo/'Package.resolved').read_bytes();(out/'Package.resolved.after').write_bytes(current)
 if after.returncode!=0 or after.stdout or ('lock' in globals() and current!=lock):status=1
 (out/'overall.exit').write_text(str(status)+'\n')
 with (out/'SHA256SUMS').open('w') as index:
  for p in sorted(out.rglob('*')):
   if p.is_file() and p.name!='SHA256SUMS':index.write(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.relative_to(out).as_posix()+'\n')
sys.exit(status)
