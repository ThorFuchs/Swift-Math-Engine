#!/usr/bin/env python3
"""Independently reconcile exact-revision Linux and macOS structural receipts."""
import hashlib,json,pathlib,re,shutil,subprocess,sys,tempfile
if len(sys.argv)!=5: raise SystemExit('usage: join.py LINUX_DIR MACOS_DIR COMMIT TREE')
linux,mac,commit,tree=pathlib.Path(sys.argv[1]),pathlib.Path(sys.argv[2]),sys.argv[3],sys.argv[4]
assert linux.resolve()!=mac.resolve() and re.fullmatch('[0-9a-f]{40}',commit) and re.fullmatch('[0-9a-f]{40}',tree)
repo=pathlib.Path(__file__).resolve().parents[2]
worker='RhoeMathTeXTests.MacroPilotWorkerTests/testCrashIsolatedMacroPilotWorker'
required={'source-before','imports','transformations','xml-diagnostic','restore','graph','dump','target-closure','build','discover','test','membership','client-build','client-graph','client-checkout','client-run','client-linkage','client-verify','source-after','stream-controls','font-imports','font-tests','font-targets','font-observation','font-client-build','font-client-graph','font-client-checkout','font-client-source','font-client-run','font-client-linkage','font-client-verify','layout-imports','layout-targets','reader-coverage','caller-mutation','caller-mutation-during','caller-source-after','fixture-client-build','fixture-client-graph','fixture-client-checkout','fixture-client-run','fixture-client-linkage','fixture-client-verify','native-imports','native-targets','native-tests','render-imports','render-targets'}
required |= {'swiftui-imports','swiftui-targets','pin-tests','manifest-tests','entrypoints'}
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def verify(root,platform):
 index=root/'SHA256SUMS'; hashes={}
 for line in index.read_text().splitlines():
  digest,name=line.split(None,1);name=name.strip();path=root/name
  assert re.fullmatch('[0-9a-f]{64}',digest) and name not in hashes and path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(root.resolve()) and sha(path)==digest,name
  hashes[name]=digest
 assert set(hashes)=={str(p.relative_to(root)) for p in root.rglob('*') if p.is_file() and p.name!='SHA256SUMS'}
 assert (root/'overall.exit').read_text().strip()=='0'
 stages=required | ({'donor-comparison','worker-debug','worker-release-build','worker-release','worker-compare','native-oracle-source','native-oracle-build','native-client-build','native-client-graph','native-client-checkout','native-client-linkage','native-donor-live','native-destination-live','native-live-compare','native-client-verify','shared-worker-debug','shared-worker-release','headless-96','shared-v4','render-oracle-source','render-oracle-build','render-client-build','render-client-graph','render-client-checkout','render-client-linkage','render-donor','render-destination','render-reader-build','render-reader-donor','render-reader-destination','render-comparison','render-client-verify','shared-evidence-verify','audit-alternate','audit-artifact','audit-extra','audit-lab','audit-reconciliation','audit-residual','supervised-replays','audit-evidence-verify','partition-controls','swiftui-original','swiftui-original-verify','swiftui-oracle-source','swiftui-oracle-build','swiftui-client-build','swiftui-client-graph','swiftui-client-checkout','swiftui-client-linkage','swiftui-donor','swiftui-client','swiftui-reader-build','swiftui-reader-donor','swiftui-reader-client','swiftui-compare','swiftui-client-verify'} if platform=='macos' else set())
 for stage in stages:
  assert (root/(stage+'.exit')).read_text().strip()=='0',stage
  assert stage+'.log' in hashes and stage+'.command' in hashes
 env=(root/'environment.log').read_text();assert f'commit={commit}\n' in env and f'tree={tree}\n' in env and f'github_sha={commit}\n' in env
 assert not (root/'source-before.log').read_text().strip() and not (root/'source-after.log').read_text().strip()
 assert (root/'Package.resolved.before').read_bytes()==(root/'Package.resolved.after').read_bytes()==(repo/'Package.resolved').read_bytes()
 restored=json.loads((root/'restore-details/restored.json').read_text());assert restored['status']=='verified' and len(restored['members'])==281 and restored['derivedIndexSHA256']=='c5d1f1e95c75323b82ee325f2f56be220e1ee1ccdd745678a725b699dec8b25a'
 for group in ('admission','additional','mathml','k201','o301'):
  for stage in ('first','repeat'):assert (root/'restore-details'/f'{group}-{stage}.exit').read_text().strip()=='0'
  assert (root/'restore-details'/f'{group}-conflict.exit').read_text().strip()!='0'
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.2/validate_graph.py'),str(root/'dump.log')],check=True,stdout=subprocess.DEVNULL)
 membership=json.loads((root/'membership.json').read_text()); assert membership['platform']==platform and not membership['failed'];assert membership['swiftTestingStructuredSHA256']==hashes['test-results-swift-testing.xml']
 plan=json.loads((repo/'Docs/SM02.2/TestPlan.json').read_text());additions=json.loads((repo/'Docs/SM02.3.0/TestAdditions.json').read_text());font=json.loads((repo/'Docs/SM02.3.1/TestAdditions.json').read_text());assert len(additions)==len(set(additions))==5 and len(font)==len(set(font))==92 and not (set(additions)|set(font))&set(plan[platform]) and not set(additions)&set(font);extra=json.loads((repo/'Docs/SM02.3.2/TestAdditions.json').read_text())[platform];assert len(extra)==len(set(extra)) and not set(extra)&set(plan[platform]+additions+font);native=json.loads((repo/'Docs/SM02.4.1/TestAdditions.json').read_text());extra2=native[platform];deferred=native['deferredMacOS'] if platform=='macos' else [];assert membership['deferred']==deferred and membership['discoveredAll']==sorted(membership['discovered']+deferred);render=json.loads((repo/'Docs/SM02.4.2/TestAdditions.json').read_text());extra3=render[platform];ui=json.loads((repo/'Docs/SM02.4.3/TestAdditions.json').read_text())[platform];assert len(ui)==(3 if platform=='macos' else 0) and len(ui)==len(set(ui));assert membership['discovered']==sorted(plan[platform]+additions+font+extra+extra2+extra3+ui);subprocess.run([sys.executable,str(repo/'Scripts/SM02.3.0/verify_stream.py'),str(root)],check=True,stdout=subprocess.DEVNULL);assert 'stream-controls.json' in hashes and sha(root/'stream-controls.json')==hashes['stream-controls.json'];subprocess.run([sys.executable,str(repo/'Scripts/SM02.3.1/verify_observation.py'),str(root)],check=True,stdout=subprocess.DEVNULL);assert 'font-observation.json' in hashes and sha(root/'font-observation.json')==hashes['font-observation.json'];subprocess.run([sys.executable,str(repo/'Scripts/SM02.3.1/verify_font_client.py'),str(root),commit],check=True,stdout=subprocess.DEVNULL);subprocess.run([sys.executable,str(repo/'Scripts/SM02.3.1/validate_targets.py'),str(root/'dump.log')],check=True,stdout=subprocess.DEVNULL);subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.1/verify_targets.py'),str(root/'dump.log'),platform],check=True,stdout=subprocess.DEVNULL)
 assert membership['skipped']==(sorted(render['expectedSkippedMacOS']) if platform=='macos' else [])
 assert len(membership['discovered'])==len(membership['executed'])==len(set(membership['discovered'])) and membership['discovered']==membership['executed']
 assert sorted(membership['passed']+membership['skipped'])==membership['discovered']
 registry=json.loads((repo/'Docs/SM02.1/RegistryOracle.json').read_text())['cases'];vectors=json.loads((repo/'Scripts/SM01/plan.json').read_text())['vectors']; assert membership['registry']==registry and membership['bootstrapVectors']==vectors
 pins=json.loads((root/'client-Package.resolved').read_text())['pins'];expected={'swift-math-engine':('https://github.com/ThorFuchs/Swift-Math-Engine.git',commit),'swift-crypto':('https://github.com/apple/swift-crypto.git','b0b1963823fe828065ef49c09c8c9489f43cf7be'),'swift-asn1':('https://github.com/apple/swift-asn1.git','97fd57437fc94cfa6b62f2b8f84c50f433534e17')};assert len(pins)==len(expected)
 for pin in pins:assert (pin['location'],pin['state']['revision'])==expected[pin['identity']]
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.3.2/verify_fixture_client.py'),str(root),commit],check=True,stdout=subprocess.DEVNULL)
 assert (root/'client-checkout.log').read_text().strip()==commit
 client=(root/'client-run.log').read_text()
 for word in ('ordinary=compiled mode=inline core=exported utf8=exact','ordinary=compiled mode=display core=exported utf8=exact','malformed=rejected same-engine=recovered','scoped=verified generated-relation=verified presentation=exported core-macro=refused unauthenticated=refused'):assert word in client
 for word in ('RhoeMathLayout','RhoeMathAppleFonts','RhoeMathQuartz','RhoeMathFontData','RhoeMathOpenTypeResources','RhoeMathKaTeXResources','SwiftUI','CoreText','Quartz'):assert word not in (root/'client-build.log').read_text()
 for word in ('SwiftUI','CoreText','Quartz'):assert word not in (root/'client-linkage.log').read_text()
 paths=list(root.glob('w25-output/*/STAGES.json'));assert len(paths)==1;w25=json.loads(paths[0].read_text());assert w25['inputSHA256']=='be5d4292302fdbf255ddbc7501d56eb1bb641ed14482f15fe088df4da674a32c' and w25['primarySourceStarts']==w25['primaryReturnedOutcomes']==78 and w25['separateRecoverySourceStarts']==79 and w25['referenceAssertions']==0 and w25['recordOnly'] is True
 assert len(w25['rows'])==len({r['id'] for r in w25['rows']})==78 and all(r.get('sameCompilerRecoveryConserved') is True for r in w25['rows'])
 if platform=='macos':
  summaries=[json.loads((root/'workers'/mode/'summary.json').read_text()) for mode in ('debug','release')]
  for summary in summaries:
   assert summary['source']==commit and len(summary['rows'])==16 and re.fullmatch('[0-9a-f]{64}',summary['binarySHA256'])
   for row in summary['rows']:
    directory=root/'workers'/summary['configuration']/(row['case']+'-'+row['stackMode']);journal=[json.loads(l) for l in (directory/'journal.jsonl').read_text().splitlines()];assert len(journal)==2 and [e['event'] for e in journal]==['CASE_START','CASE_END']; assert all(e['sourceSHA']==commit and e['binarySHA256']==summary['binarySHA256'] and not e['isMainThread'] for e in journal);assert sha(directory/'draft.json')==row['draftSHA256'];assert (directory/'process.exit').read_text().strip()=='0'
  a={(r['case'],r['stackMode']):(r['semantic'],r['draftSHA256']) for r in summaries[0]['rows']};b={(r['case'],r['stackMode']):(r['semantic'],r['draftSHA256']) for r in summaries[1]['rows']};assert len(a)==len(b)==16 and a==b
  for case in {k[0] for k in a}:assert a[(case,'small')]==a[(case,'natural')]
  donor=list((root/'donor-serialized').glob('*.json'));assert len(donor)==14
  for p in donor:assert p.read_bytes()==(root/'destination-serialized'/p.name).read_bytes()
 return {'indexedMembers':len(hashes),'indexSHA256':sha(index),'environmentSHA256':hashes['environment.log'],'testLogSHA256':hashes['test.log'],'membershipSHA256':hashes['membership.json'],'restoredInputCount':281,'testCount':len(membership['discovered']),'passedCount':len(membership['passed']),'skipped':membership['skipped']},membership,w25,restored
l,lm,lw,lr=verify(linux,'linux');m,mm,mw,mr=verify(mac,'macos')
assert (linux/'stream-controls.json').read_bytes()==(mac/'stream-controls.json').read_bytes();assert json.loads((linux/'font-observation.json').read_text())==json.loads((mac/'font-observation.json').read_text());extra=json.loads((repo/'Docs/SM02.3.2/TestAdditions.json').read_text());native=json.loads((repo/'Docs/SM02.4.1/TestAdditions.json').read_text());mac_only=(set(extra['macos'])-set(extra['linux'])) | set(native['macos']);linux_only=(set(extra['linux'])-set(extra['macos'])) | set(native['linux']);render=json.loads((repo/'Docs/SM02.4.2/TestAdditions.json').read_text());ui=json.loads((repo/'Docs/SM02.4.3/TestAdditions.json').read_text());mac_only|=set(render['macos'])|set(ui['macos']);linux_only|=set(render['linux'])|set(ui['linux']);assert len(mac_only)==250+len(render['macos'])+len(ui['macos']) and len(linux_only)==1+len(render['linux'])+len(ui['linux']) and len(native['deferredMacOS'])==1;assert set(mm['discovered'])-mac_only-{worker}==set(lm['discovered'])-linux_only and set(mm['passed'])-mac_only==set(lm['passed'])-linux_only and set(mm['executed'])-mac_only-{worker}==set(lm['executed'])-linux_only
for root in (linux,mac):
 for directory,marker in [('caller-mutation-details','changed-before-second-open'),('caller-mutation-during-details','changed-after-65536-second-pass-bytes')]:
  details=root/directory;result=json.loads((details/'result.json').read_text());assert result['inputBytes']==132095485 and result['originalSHA256']=='86a0753c9efc4dd328869fcdea63b61419760ed2c806ba7ac81eb147adbcc9f6' and result['changedSHA256']=='46f5dac48611cd51c13183814f5c41571ee9483fff989437c7842de0a92cda7f' and result['marker']==marker and (details/'marker').read_text()==marker+'\n' and result['callerExit']!=0 and result['publishedReplayLedger'] is False and result['readerRefusal']=='Evidence stream hash/length mismatch'
  raw=(details/'actual-caller.log').read_text();assert 'Evidence stream hash/length mismatch' in raw and 'B18_K19_ACTUAL_FRAMEWORK_REPLAY_LEDGER=' not in raw and int((details/'actual-caller.exit').read_text())==result['callerExit']
lreader=json.loads((linux/'reader-coverage.json').read_text());mreader=json.loads((mac/'reader-coverage.json').read_text());assert lreader['result']==mreader['result']=='verified' and lreader['k201LedgerSHA256']==mreader['k201LedgerSHA256'] and lreader['k201Rows']==mreader['k201Rows']==1221 and lreader['o301WorkerProgressRecords']==0 and mreader['o301WorkerProgressRecords']==47 and lreader['savedDisplayObservations']==mreader['savedDisplayObservations']==json.loads((repo/'Docs/SM02.3.2/DisplayWitness.json').read_text())['records']
for row in lreader['savedDisplayObservations']:
 name=row['corpus']+'-'+str(row['execution'])+'.json';assert (linux/'display-witness'/name).read_bytes()==(mac/'display-witness'/name).read_bytes()==(repo/row['donorBytesPath']).read_bytes()
assert lm['registry']==mm['registry'] and lm['bootstrapVectors']==mm['bootstrapVectors'] and lw['rows']==mw['rows'] and lr['members']==mr['members']
for root,platform in [(linux,'linux'),(mac,'macos')]:
 coverage=json.loads((root/'native-test-coverage.json').read_text());assert coverage['result']=='verified' and coverage['platform']==platform and coverage['nativeAddedExecuted']==len(native[platform]) and coverage['deferred']==(native['deferredMacOS'] if platform=='macos' else [])
 with tempfile.TemporaryDirectory(prefix='sm0241-native-tests-') as directory:
  scratch=pathlib.Path(directory);shutil.copyfile(root/'membership.json',scratch/'membership.json')
  subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.1/verify_native_tests.py'),str(scratch),platform],cwd=repo,check=True,stdout=subprocess.DEVNULL)
  assert (scratch/'native-test-coverage.json').read_bytes()==(root/'native-test-coverage.json').read_bytes()
subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.1/verify_native_client.py'),str(mac),commit],check=True,stdout=subprocess.DEVNULL)
with tempfile.TemporaryDirectory(prefix='sm0241-independent-') as directory:
 fresh=pathlib.Path(directory)/'comparison.json'
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.1/compare_live.py'),str(mac/'native-donor-live.log'),str(mac/'native-destination-live.log'),str(fresh)],check=True,stdout=subprocess.DEVNULL)
 assert fresh.read_bytes()==(mac/'native-live-comparison.json').read_bytes()
oracle=json.loads((mac/'native-oracle-source-ledger.json').read_text());assert oracle['donorCommit']=='591a1745c4243d28b460c33d2fa47d94f05fbd51' and oracle['donorTree']=='b3dfe605a0668d522fbda513040958b39028c9ce' and len(oracle['files'])==286
with tempfile.TemporaryDirectory(prefix='sm0241-oracle-') as directory:
 reconstructed=pathlib.Path(directory)/'donor'
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.1/build_oracle.py'),str(repo),str(reconstructed)],check=True,stdout=subprocess.DEVNULL)
 assert (reconstructed/'oracle-source-ledger.json').read_bytes()==(mac/'native-oracle-source-ledger.json').read_bytes()

with tempfile.TemporaryDirectory(prefix='sm0242-partition-') as directory:
 fresh=pathlib.Path(directory)/'test-partition.json'
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.2/verify_partition.py'),str(mac),str(fresh)],cwd=repo,check=True,stdout=subprocess.DEVNULL)
 assert fresh.read_bytes()==(mac/'test-partition.json').read_bytes()
subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.2/verify_client.py'),str(mac),commit],check=True,stdout=subprocess.DEVNULL)
with tempfile.TemporaryDirectory(prefix='sm0242-render-') as directory:
 fresh=pathlib.Path(directory)/'comparison.json'
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.2/compare_render.py'),str(mac/'render-donor'),str(mac/'render-destination'),str(fresh)],check=True,stdout=subprocess.DEVNULL)
 assert fresh.read_bytes()==(mac/'render-comparison.json').read_bytes()
with tempfile.TemporaryDirectory(prefix='sm0242-oracle-') as directory:
 reconstructed=pathlib.Path(directory)/'donor'
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.2/build_oracle.py'),str(repo),str(reconstructed)],check=True,stdout=subprocess.DEVNULL)
 assert (reconstructed/'oracle-source-ledger.json').read_bytes()==(mac/'render-oracle-source-ledger.json').read_bytes()
assert len(json.loads((mac/'render-oracle-source-ledger.json').read_text())['files'])==298
for root,platform in [(linux,'linux'),(mac,'macos')]:
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.2/verify_targets.py'),str(root/'dump.log'),platform],check=True,stdout=subprocess.DEVNULL)
shared=json.loads((mac/'shared-evidence.json').read_text());assert shared['commit']==commit and shared['tree']==tree and shared['workerExecutions']==24 and shared['headlessCorpusCases']==96 and shared['sharedV4Cases']==18
with tempfile.TemporaryDirectory(prefix='sm0242-shared-') as directory:
 scratch=pathlib.Path(directory)
 for name in ('shared-workers','headless96','shared-v4'):shutil.copytree(mac/name,scratch/name)
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.2/verify_shared.py'),str(scratch),commit,tree],check=True,stdout=subprocess.DEVNULL)
 assert (scratch/'shared-evidence.json').read_bytes()==(mac/'shared-evidence.json').read_bytes()
with tempfile.TemporaryDirectory(prefix='sm0242-audits-') as directory:
 fresh=pathlib.Path(directory)/'supervised-audits.json'
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.2/verify_audits.py'),str(mac),commit,str(fresh)],check=True,stdout=subprocess.DEVNULL)
 assert fresh.read_bytes()==(mac/'supervised-audits.json').read_bytes()
for root,platform in [(linux,'linux'),(mac,'macos')]:
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.3/verify_targets.py'),str(root/'dump.log'),platform],check=True,stdout=subprocess.DEVNULL)
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.3-R1/verify_resolution.py'),str(root),platform,commit],check=True,stdout=subprocess.DEVNULL)
with tempfile.TemporaryDirectory(prefix='sm0243-original-') as directory:
 scratch=pathlib.Path(directory);shutil.copyfile(mac/'swiftui-original.log',scratch/'swiftui-original.log');shutil.copytree(mac/'swiftui-original',scratch/'swiftui-original')
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.3/verify_original_tests.py'),str(scratch)],check=True,stdout=subprocess.DEVNULL)
 assert (scratch/'swiftui-original-tests.json').read_bytes()==(mac/'swiftui-original-tests.json').read_bytes()
subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.3/verify_client.py'),str(mac),commit],check=True,stdout=subprocess.DEVNULL)
with tempfile.TemporaryDirectory(prefix='sm0243-ui-') as directory:
 fresh=pathlib.Path(directory)/'comparison.json'
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.3/compare_ui.py'),str(mac/'swiftui-donor'),str(mac/'swiftui-client'),str(fresh)],check=True,stdout=subprocess.DEVNULL)
 assert fresh.read_bytes()==(mac/'swiftui-comparison.json').read_bytes()
with tempfile.TemporaryDirectory(prefix='sm0243-oracle-') as directory:
 reconstructed=pathlib.Path(directory)/'donor'
 subprocess.run([sys.executable,str(repo/'Scripts/SM02.4.3/build_oracle.py'),str(repo),str(reconstructed)],check=True,stdout=subprocess.DEVNULL)
 assert (reconstructed/'oracle-source-ledger.json').read_bytes()==(mac/'swiftui-oracle-source-ledger.json').read_bytes()
assert len(json.loads((mac/'swiftui-oracle-source-ledger.json').read_text())['files'])==300
print(json.dumps({'testPartitionSHA256':sha(mac/'test-partition.json'),'cancellationTestExecution':'isolated once; original test unchanged','supervisedAuditSHA256':sha(mac/'supervised-audits.json'),'supervisedReplayCases':618,'supervisedAuditMethods':6,'nativeRenderingComparisonSHA256':sha(mac/'render-comparison.json'),'nativeSharedEvidenceSHA256':sha(mac/'shared-evidence.json'),'nativeClient':'exact revision','nativeWorkerExecutions':24,'structuralNativeCorpus':96,'sharedV4Cases':18,'renderMacOSAdditions':len(render['macos']),'schema':'SM02.4.3.join.v1','swiftUIComparisonSHA256':sha(mac/'swiftui-comparison.json'),'swiftUIOriginalTestsSHA256':sha(mac/'swiftui-original-tests.json'),'swiftUIMacOSAdditions':len(ui['macos']),'commit':commit,'tree':tree,'result':'matched','linux':l,'macos':m,'registryObservations':24,'bootstrapVectors':7,'incrementalVectors':7,'streamedOriginalCorpora':2,'streamRefusals':3,'fontAdditionalTests':92,'fontObservation':'matched','fontClients':2,'restoredInputs':281,'w25Rows':78,'w25Scope':'record-only; no reference assertions','macosWorkerObservations':32,'donorSemanticComparisons':14,'readerK201Rows':1221,'readerK201LedgerSHA256':lreader['k201LedgerSHA256'],'o301WorkerProgressRecords':47,'savedDisplayObservations':4,'freshNativeDonorDestinationObservations':30,'freshNativeComparisonSHA256':sha(mac/'native-live-comparison.json'),'nativeMacOSAddedExecuted':246,'privateInputDeferredTests':native['deferredMacOS'],'originalK201CallerMutation':'both hosts refused before publication for between-pass and during-consumption changes'},indent=2,sort_keys=True))
