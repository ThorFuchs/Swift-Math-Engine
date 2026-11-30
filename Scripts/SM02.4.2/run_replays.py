#!/usr/bin/env python3
"""Run the donor's supervised replay tests in bounded, separately logged batches."""
import json,os,pathlib,signal,subprocess,sys
out=pathlib.Path(sys.argv[1]);workspace=pathlib.Path(sys.argv[2]);base=out/'supervised-replays';base.mkdir()
spec=json.loads((workspace/'Specs/RC1/S2/SHARED_REPLAY_INPUTS.json').read_text());assert spec['schema']=='RC1.SharedReplay.Inputs.v1' and len(spec['cases'])==309
receipts=[]
for profile in ('v12','v13'):
 for start in range(0,309,10):
  end=min(start+10,309);directory=base/f'{profile}-{start:03d}-{end:03d}';directory.mkdir();env=os.environ.copy();env['RHOE_SHARED_REPLAY_DIR']=str(directory)
  if profile=='v12':env.update(RHOE_SHARED_REPLAY_FROM=str(start),RHOE_SHARED_REPLAY_TO=str(end));method='RhoeMathHeadlessTests.SharedRouteReplayTests/testSharedV12ReplayBatch'
  else:env['RHOE_SHARED_REPLAY_INDICES']=','.join(map(str,range(start,end)));method='RhoeMathHeadlessTests.SharedV13ReplayTests/testSharedV13ReplayBatch'
  cmd=['swift','test','--skip-build','--jobs','2','--filter',method];(directory/'command.json').write_text(json.dumps({'command':cmd,'profile':profile,'from':start,'toExclusive':end},sort_keys=True)+'\n')
  process=subprocess.Popen(cmd,cwd=workspace,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,start_new_session=True)
  try:
   log,_=process.communicate(timeout=240);code=process.returncode
  except subprocess.TimeoutExpired:
   os.killpg(process.pid,signal.SIGTERM)
   try:log,_=process.communicate(timeout=10)
   except subprocess.TimeoutExpired:os.killpg(process.pid,signal.SIGKILL);log,_=process.communicate()
   code=124
  (directory/'process.log').write_bytes(log);(directory/'process.exit').write_text(str(code)+'\n')
  if code!=0:raise SystemExit(f'{profile} batch {start}:{end} failed: {code}')
  events=[json.loads(x) for x in (directory/'journal.jsonl').read_text().splitlines()];assert len(events)==2*(end-start)
  for i in range(start,end):
   first,last=events[2*(i-start):2*(i-start)+2];assert first['event']=='CASE_START' and first['index']==i and first['id']==spec['cases'][i]['id'];assert last['event']=='CASE_END' and last['id']==first['id'] and last['source']==spec['cases'][i]['source']
  receipts.append({'profile':profile,'start':start,'endExclusive':end,'cases':end-start,'exit':code})
(base/'batches.json').write_text(json.dumps({'status':'observed','scope':'Original finite replay observations; output records are not asserted donor equivalence.','batches':receipts},sort_keys=True,indent=2)+'\n');print('observed both original 309-case supervised replay profiles in',len(receipts),'bounded processes')
