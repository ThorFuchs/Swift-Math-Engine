#!/usr/bin/env bash
# Runs the package tests: give the evidence-writing tests their output
# directories, then run `swift test`.
#
# Usage: Scripts/CI/test.sh [extra swift test arguments]
# Work files go to $RUNNER_TEMP (CI) or a fresh temporary directory; nothing is
# written into the checkout.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo"
base="${RUNNER_TEMP:-$(mktemp -d)}/swift-math-engine-ci"
out="$base/output"
rm -rf "$base"
mkdir -p "$out"/{m02,m05,m13,m25,m26}-output \
         "$out"/{lexer-audit,macro-presentation}

export RHOE_ZERO_LEXER_DIR="$out/lexer-audit"
export RHOE_S2_MACRO_ARTIFACT_DIR="$out/macro-presentation"
export RHOE_M02_EVIDENCE_DIR="$out/m02-output"
export RHOE_M05_EVIDENCE_DIR="$out/m05-output"
export RHOE_M13_EVIDENCE_ROOT="$out/m13-output"
export RHOE_M25_EVIDENCE_ROOT="$out/m25-output"
export RHOE_M26_EVIDENCE_ROOT="$out/m26-output"

# Timing-sensitive: its 15-second test semaphore can expire under load, so it
# runs on its own after the main pass.
cancel_test=headlessCancellationAfterWorkClosesAndDoesNotPublish

echo "== swift test"
swift test --jobs 2 --skip "$cancel_test" "$@"
if [[ "$(uname -s)" == "Darwin" ]]; then
    echo "== swift test (isolated cancellation test)"
    swift test --skip-build --jobs 2 --filter "$cancel_test"
fi
