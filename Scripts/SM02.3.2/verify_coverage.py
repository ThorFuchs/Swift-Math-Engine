#!/usr/bin/env python3
"""Reconcile actual reader, original K201 replay and macOS O301 worker evidence."""
import collections,hashlib,json,pathlib,re,sys
root=pathlib.Path(sys.argv[1]);platform=sys.argv[2];assert platform in ('linux','macos')
m=json.loads((root/'membership.json').read_text());text=(root/'test.log').read_text()
assert not m['failed']
names={x.rsplit('/',1)[-1].removesuffix('()').rsplit('.',1)[-1] for x in m['passed']}
required={'testActualReaderPropagatesCallbackErrors','testActualReaderRejectsChangedTruncatedAndOversizedBeforeCallbacks','testActualReaderRejectsMutationDuringConsumptionBeforePublication','testOriginalK201AndO301ThroughActualBoundedReader','testOriginalSavedDisplayListsMatchIndependentDonorBytes','k19FullHistorical1221SourceAnd1101CoreReplayKeeps967BundlesAndEnumeratesNumericChanges'}
assert required<=names,sorted(required-names)
matches=re.findall(r'B18_K19_ACTUAL_FRAMEWORK_REPLAY_LEDGER=(\[[^\n]*\])',text);assert len(matches)==1
rows=json.loads(matches[0]);assert len(rows)==len({(x['id'],x['mode']) for x in rows})==1221
assert collections.Counter(x['source'] for x in rows)=={'compiled':1101,'rejected':120}
assert collections.Counter(x['legacyCore'] for x in rows)=={'exported':967,'unsupported':134,'notRun':120}
assert collections.Counter(x['convergenceCore'] for x in rows)=={'exported':1053,'unsupported':48,'notRun':120}
assert all(x['native']=='notRunByThisFramework' for x in rows)
display=[]
for line in re.findall(r'^SM0232_SAVED_DISPLAY [^\n]+',text,re.M):
    record=dict(field.split('=',1) for field in line.split()[1:])
    for key in ('execution','operations','bytes'):record[key]=int(record[key])
    assert record['corpus'] in ('K201','O301') and record['execution'] in (0,1)
    name=record['corpus']+'-'+str(record['execution'])+'.json'
    record['donorBytesPath']='Docs/SM02.3.2/DonorWitness/SavedDisplay/'+name
    expected=pathlib.Path(record['donorBytesPath']).read_bytes();actual=(root/'display-witness'/name).read_bytes()
    assert actual==expected and len(actual)==record['bytes'] and hashlib.sha256(actual).hexdigest()==record['sha256']
    display.append(record)
oracle=json.loads(pathlib.Path('Docs/SM02.3.2/DisplayWitness.json').read_text())
assert hashlib.sha256(pathlib.Path('Docs/SM02.3.2/DonorWitness/DisplayWitness.swift.txt').read_bytes()).hexdigest()==oracle['programSHA256']
assert hashlib.sha256(pathlib.Path('Docs/SM02.3.2/DonorWitness/Package.swift.txt').read_bytes()).hexdigest()==oracle['manifestSHA256']
donor=oracle['records']
assert len(display)==4 and display==donor and {p.name for p in (root/'display-witness').iterdir()}=={x['corpus']+'-'+str(x['execution'])+'.json' for x in display}
workers=[]
if platform=='linux': assert 'testMissingLocalPinnedEvidenceRetainsLinuxRefusal' in names
if platform=='macos':
    expected={'testFrozenO3Deep16KeepsExactReleasedDocumentsOnLabSizedWorkerStack','testBoundedWorkerMatchesLargeStackWithUnchangedBudgetAndFailedCallState','pinnedEvidenceCorruptPresentBytesAndWrongGitHashRefuse','pinnedEvidenceGitDataAndTwoPassStreamKeepExactOriginalBytes'}
    assert expected<=names,sorted(expected-names)
    workers=[json.loads(x) for x in re.findall(r'B20_PARSER_WORKER_PROGRESS=(\{[^\n]*\})',text)]
    assert len(workers)==47 and collections.Counter(x['phase'] for x in workers)=={'workerStarted':3,'beforeCompile':22,'afterCompile':22}
    assert {x['requestedStackBytes'] for x in workers}=={524288,8388608}
    assert all(x['actualStackBytes']>=x['requestedStackBytes'] and x['isMainThread'] is False for x in workers)
out={'k201Rows':len(rows),'k201LedgerSHA256':hashlib.sha256(matches[0].encode()).hexdigest(),'k201Counts':{'compiled':1101,'rejected':120,'legacyExported':967,'convergenceExported':1053},'savedDisplayObservations':display,'readerControlMethods':sorted(required),'o301WorkerProgressRecords':len(workers),'o301RequestedStackBytes':sorted({x['requestedStackBytes'] for x in workers}),'result':'verified'}
(root/'reader-coverage.json').write_text(json.dumps(out,indent=2,sort_keys=True)+'\n');print(json.dumps(out,sort_keys=True))
