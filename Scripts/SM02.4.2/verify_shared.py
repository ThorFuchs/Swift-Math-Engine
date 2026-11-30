#!/usr/bin/env python3
"""Recheck supervised original worker and corpus evidence without weakening it."""
import hashlib,json,pathlib,sys
out=pathlib.Path(sys.argv[1]);commit=sys.argv[2];tree=sys.argv[3]
repo=pathlib.Path(__file__).resolve().parents[2]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
expected_cases={'underbrace','mixed-v3','delimiter-v3','grouped-v4','recursive','relation-v15'}
baseline=repo/'Tests/Fixtures/RC1/RM01_2_S2_WORKER_BASELINE.json'
receipts=[]
for mode in ('debug','release'):
 root=out/'shared-workers'/mode;receipt=json.loads((root/'receipt.json').read_text());receipts.append(receipt)
 assert receipt['source']==commit and receipt['tree']==tree and receipt['configuration']==mode and receipt['baselineSHA256']==sha(baseline) and not receipt['stopReason'] and not receipt['trackedStatusAfter']
 assert len(receipt['cases'])==12 and set(receipt['semanticPairEquality'])==expected_cases and all(receipt['semanticPairEquality'].values())
 assert {(r['case'],r['mode']) for r in receipt['cases']}=={(c,m) for c in expected_cases for m in ('small','natural')}
 for r in receipt['cases']:
  assert r['verifiedReturn'] and r['exitCode']==0 and r['starts']==r['ends']==1 and not r['processGroupStillPresent']
  path=root/(r['case']+'-'+r['mode']);assert sha(path/'semantic.json')==r['semanticSHA256'] and sha(path/'xctest.log')==r['logSHA256']
  journal=[json.loads(l) for l in (path/'journal.jsonl').read_text().splitlines()];assert len(journal)==2 and [e['event'] for e in journal]==['CASE_START','CASE_END']
  assert all(e['sourceSHA']==commit and e['binarySHA256']==receipt['binarySHA256'] and e['isMainThread'] is False for e in journal)
  if r['mode']=='small':assert 524288<=r['actualStackBytes']<=544*1024
  if r['case']!='relation-v15':assert r['s2BaselineConserved'] is True
assert {(r['case'],r['mode'],r['semanticSHA256']) for r in receipts[0]['cases']}=={(r['case'],r['mode'],r['semanticSHA256']) for r in receipts[1]['cases']}
rows=[json.loads(x) for x in (out/'headless96/journal.jsonl').read_text().splitlines()];assert len(rows)==192
inputs=json.loads((repo/'Specs/RC1/ZeroAudit/PROFILE_RECONCILIATION.json').read_text())['rows'];assert len(inputs)==96
for i,item in enumerate(inputs):
 start,row=rows[2*i:2*i+2];assert start=={'event':'CASE_START','caseID':item['caseID']} and row['caseID']==item['caseID'] and row['source']==item['source'] and row['prior']=={k:item['v5'][k] for k in ('projectionStatus','layoutStatus','drawStatus')} and row['status'] in ('returned','failed')
 if row['status']=='returned':assert row['prior']['drawStatus']=='returned' and row['pdfPages']>=1 and row['layoutProfile']=='OpenTypeMath.W25.v5' and sha(out/'headless96'/row['pdfPath'])==row['pdfSHA256']
 else:assert row['prior']['drawStatus']!='returned' and row['stage']==('projection' if row['prior']['projectionStatus']=='failed' else 'layout')
v4=json.loads((out/'shared-v4/STAGES.json').read_text());ref=repo/'Specs/RC1/S2/SHARED_V4_REFERENCE_CORPUS.json';spec=json.loads(ref.read_text())
assert v4['schema']=='RC1.SharedV4.StageCorpus.v1' and v4['source']==commit and v4['referenceSHA256']==sha(ref) and len(v4['cases'])==18
for row,item in zip(v4['cases'],spec['cases']):
 assert (row['id'],row['source'],row['reference'])==(item['id'],item['source'],item['reference'])
 for backend,result in row.get('outputs',{}).items():
  if result['native']=='drawn':
   for key,suffix in [('pdfSHA256','.pdf'),('inspectionSHA256','.inspection.json'),('displayListSHA256','.display.json'),('resourcesSHA256','.resources.json'),('mathMLSHA256','.mathml')]: assert sha(out/'shared-v4'/(row['id']+'-'+backend+suffix))==result[key]
result={'schema':'SM02.4.2.shared-evidence.v1','commit':commit,'tree':tree,'workerExecutions':24,'workerPairs':6,'headlessCorpusCases':96,'headlessReturned':sum(r['status']=='returned' for r in rows[1::2]),'headlessRefused':sum(r['status']=='failed' for r in rows[1::2]),'sharedV4Cases':18,'scope':'Original supervised tests; observations retain their original assertions and do not establish full semantic or visual equivalence.'}
(out/'shared-evidence.json').write_text(json.dumps(result,sort_keys=True,indent=2)+'\n');print(json.dumps(result,sort_keys=True))
