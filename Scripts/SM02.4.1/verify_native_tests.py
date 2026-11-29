#!/usr/bin/env python3
"""Check original owner, session, helper-dependent and privacy dispositions."""
import json,pathlib,sys
root=pathlib.Path(sys.argv[1]);platform=sys.argv[2];m=json.loads((root/'membership.json').read_text());plan=json.loads(pathlib.Path('Docs/SM02.4.1/TestAdditions.json').read_text());passed=set(m['passed']);executed=set(m['executed']);deferred=plan['deferredMacOS'] if platform=='macos' else []
assert m['deferred']==deferred and not set(deferred)&executed
required=['testExactProductionClosureAndActualFontUse','testPreparationLocksClosureAndProfile','testLifecycleRejectsReentryUnknownFontAndUseAfterClose','testCreatingThreadIsEnforcedWithoutSendableEscape','testExactActualEnvelopeAndAdvanceThenRejectsAccessAfterClose','testThrowingCallbackInvalidatesTheFaceAndNeverCallsItAgain','testWrongPhysicalThreadIsRejectedBeforeNativeAccessWithoutSendableEscape','exactPinnedFontLoadsWithoutRegistrationAndRejectsInvalidUse','nativeReceiptRejectsSubstitutionAndSizeChanges','w18CompatibilityBridgeCreatesOneRealVerifiedOwnerAndConservesOldProfile','testIndependentA12FrozenGeometryVectorsAt20And40DrawingPoints','testTopRulePreservesLogicalExtentCellPositionsAndFenceInputWhileExpandingInk']
if platform=='macos':
 names={x.rsplit('/',1)[-1].removesuffix('()').rsplit('.',1)[-1] for x in passed};assert set(required)<=names,sorted(set(required)-names);assert set(plan['macos'])<=passed
else:
 assert platform=='linux' and not plan['linux'] and not any('RhoeMathAppleFontsTests' in x or 'RhoeMathNativeContractTests' in x for x in executed)
out={'platform':platform,'result':'verified','nativeAddedExecuted':len(plan[platform]),'deferred':deferred,'requiredMacOSControls':required if platform=='macos' else [],'scope':'Original provider/session controls; no native rendering claim.'};(root/'native-test-coverage.json').write_text(json.dumps(out,indent=2,sort_keys=True)+'\n');print(json.dumps(out,sort_keys=True))
