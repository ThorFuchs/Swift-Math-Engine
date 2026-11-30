# Original supervised audit tests: retained as separately scoped observations.
mkdir -p "$out/audits/alternate" "$out/audits/artifact" "$out/audits/extra" "$out/audits/lab" "$out/audits/reconciliation" "$out/audits/residual"
stage audit-alternate env RHOE_ALTERNATE_AUDIT_DIR="$out/audits/alternate" swift test --skip-build --jobs 2 --filter 'RhoeMathHeadlessTests.ZeroAuditAlternateSelectionsTests/testOriginalFailuresAcrossExplicitSelections'
stage audit-artifact env RHOE_ZERO_ARTIFACT_DIR="$out/audits/artifact" swift test --skip-build --jobs 2 --filter 'RhoeMathHeadlessTests.ZeroAuditArtifactTests/testRetainSelectedActualOutputs'
stage audit-extra env RHOE_ZERO_EXTRA_DIR="$out/audits/extra" swift test --skip-build --jobs 2 --filter 'RhoeMathHeadlessTests.ZeroAuditExtraTests/testAuditLabInputs'
stage audit-lab env RHOE_ZERO_AUDIT_DIR="$out/audits/lab" swift test --skip-build --jobs 2 --filter 'RhoeMathHeadlessTests.ZeroAuditLabTests/testAuditLabInputs'
stage audit-reconciliation env RHOE_PROFILE_AUDIT_DIR="$out/audits/reconciliation" swift test --skip-build --jobs 2 --filter 'RhoeMathHeadlessTests.ZeroAuditOpenTypeReconciliationTests/testW24FailuresAgainstV5'
stage audit-residual env RHOE_RESIDUAL_AUDIT_DIR="$out/audits/residual" swift test --skip-build --jobs 2 --filter 'RhoeMathHeadlessTests.ZeroAuditOpenTypeResidualControlsTests/testResidualAndNeighbourControls'
stage supervised-replays python3 Scripts/SM02.4.2/run_replays.py "$out" "$workspace"
stage audit-evidence-verify python3 Scripts/SM02.4.2/verify_audits.py "$out" "$GITHUB_SHA"
