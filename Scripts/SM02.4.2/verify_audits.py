#!/usr/bin/env python3
"""Independently reconcile bounded original replay and audit observations."""
import hashlib,json,pathlib,re,sys
out=pathlib.Path(sys.argv[1]);commit=sys.argv[2];repo=pathlib.Path(__file__).resolve().parents[2]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
checks={'audit-alternate':('ZeroAuditAlternateSelectionsTests','testOriginalFailuresAcrossExplicitSelections'),'audit-artifact':('ZeroAuditArtifactTests','testRetainSelectedActualOutputs'),'audit-extra':('ZeroAuditExtraTests','testAuditLabInputs'),'audit-lab':('ZeroAuditLabTests','testAuditLabInputs'),'audit-reconciliation':('ZeroAuditOpenTypeReconciliationTests','testW24FailuresAgainstV5'),'audit-residual':('ZeroAuditOpenTypeResidualControlsTests','testResidualAndNeighbourControls')}
for stage,(cls,method) in checks.items():
 assert (out/(stage+'.exit')).read_text().strip()=='0';raw=(out/(stage+'.log')).read_text();assert f"Test Case '-[RhoeMathHeadlessTests.{cls} {method}]' passed" in raw,(cls,method)
base=out/'audits';fixture=json.loads((repo/'Sources/RhoeMathFixtureKit/Resources/fixtures-w24-canonical.json').read_text())['fixtures'];assert len(fixture)==235
extra=json.loads((repo/'Specs/RC1/ZeroAudit/EXTRA_NODE_CASES.json').read_text())['cases'];assert len(extra)==33
matrix=[json.loads(l) for l in (repo/'Specs/RC1/ZeroAudit/LAB_STAGE_MATRIX.jsonl').read_text().splitlines()];residual=[json.loads(l) for l in (repo/'Specs/RC1/ZeroAudit/RESIDUAL_CONTROL_INPUTS.jsonl').read_text().splitlines()];assert len(matrix)==235 and len(residual)==25

def lines(name):return [json.loads(l) for l in (base/name/'journal.jsonl').read_text().splitlines()]
def pairs(name,items,idkey):
 rows=lines(name);assert len(rows)==2*len(items)
 for i,item in enumerate(items):
  start,row=rows[2*i:2*i+2];identity=item[idkey];assert start['event']=='CASE_START' and start[idkey]==identity and row[idkey]==identity
  if row.get('pdfPath'):
   p=base/name/row['pdfPath'];assert sha(p)==row['pdfSHA256'] and p.stat().st_size==row['pdfBytes'] and row['pdfPages']>=1
 return rows
pairs('lab',fixture,'id');pairs('extra',extra,'id');prior=[x for x in matrix if x['rhoeSource']=='compiled' and x['openTypeNative']['status']=='failed'];assert len(prior)==96;pairs('reconciliation',prior,'caseID');pairs('residual',residual,'caseID')
alt=[x for x in matrix if x['rhoeSource']=='rejected' and x['katexReferenceParse']=='accepted'];assert len(alt)==30;rows=lines('alternate');cursor=0
for item in alt:
 start=rows[cursor];cursor+=1;assert start['event']=='CASE_START' and start['caseID']==item['caseID']
 modes=['display','inline'] if item['displayMode'] else ['inline']
 for mode in modes:
  for selection in ('macroBuiltinsV1','mixedTextUnicodeComposition'):
   row=rows[cursor];cursor+=1;assert row['caseID']==item['caseID'] and row['source']==item['source'] and row['runMode']==mode and row['selection']==selection
assert cursor==len(rows)
artifacts=json.loads((base/'artifact/outputs.json').read_text());assert len(artifacts)==24 and len({(x['id'],x['output']) for x in artifacts})==24
for row in artifacts:
 p=base/'artifact'/row['path'];assert p.stat().st_size==row['bytes'] and sha(p)==row['sha256']
 if row.get('stylesheetPath'):assert (base/'artifact'/row['stylesheetPath']).is_file()
inputs=json.loads((repo/'Specs/RC1/S2/SHARED_REPLAY_INPUTS.json').read_text());assert len(inputs['cases'])==309
root=out/'supervised-replays';batch=json.loads((root/'batches.json').read_text());assert len(batch['batches'])==62
for profile in ('v12','v13'):
 bs=[x for x in batch['batches'] if x['profile']==profile];assert len(bs)==31 and sum(x['cases'] for x in bs)==309
 for b in bs:
  start,end=b['start'],b['endExclusive'];directory=root/f'{profile}-{start:03d}-{end:03d}';assert b['exit']==0 and int((directory/'process.exit').read_text())==0
  raw=(directory/'process.log').read_text();method='testSharedV12ReplayBatch' if profile=='v12' else 'testSharedV13ReplayBatch';assert method in raw and re.search(r'Executed 1 test,? with 0 failures',raw)
  events=[json.loads(l) for l in (directory/'journal.jsonl').read_text().splitlines()];assert len(events)==2*(end-start)
  for i in range(start,end):
   first,last=events[2*(i-start):2*(i-start)+2];item=inputs['cases'][i];assert first['event']=='CASE_START' and first['index']==i and first['id']==item['id'] and last['event']=='CASE_END' and last['id']==item['id'] and last['source']==item['source']
   if last.get('inspectionSHA256'):assert sha(directory/f'{i}-inspection.json')==last['inspectionSHA256']
   for field,suffix in [('katexPDF','katex.pdf'),('openTypePDF','opentype.pdf'),('mathML','mathml.xml')]:
    observation=last[field]
    if observation['status']=='returned':
     p=directory/f'{i}-{suffix}';assert p.stat().st_size==observation['bytes'] and sha(p)==observation['sha256']
     if field!='mathML':assert observation['validPDF'] is True
result={'schema':'SM02.4.2.supervised-audit.v1','commit':commit,'result':'observed','replayProfiles':2,'replayCasesPerProfile':309,'replayBatches':62,'auditMethods':6,'canonicalCases':235,'extraCases':33,'alternateCases':30,'reconciliationCases':96,'residualCases':25,'artifactOutputs':24,'scope':'Original test assertions and finite observed results; no donor equivalence or visual equivalence is inferred.'}
result_path=pathlib.Path(sys.argv[3]) if len(sys.argv)>3 else out/'supervised-audits.json'
result_path.write_text(json.dumps(result,sort_keys=True,indent=2)+'\n');print(json.dumps(result,sort_keys=True))
