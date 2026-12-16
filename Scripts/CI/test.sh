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
# Tests that write inspection files put them under SWIFT_MATH_TEST_OUTPUT,
# one folder each.
mkdir -p "$out"/{lexer-audit,macro-presentation,core-target,feature-core-target,mathml-contract} \
         "$out"/{mathml-decorations,mathml-tables,authoring-layout,authoring,opentype-boundary} \
         "$out"/{opentype-stretch,physical-accents,quartz,renderer,composition,unicode}
export SWIFT_MATH_TEST_OUTPUT="$out"

# Timing-sensitive: its 15-second test semaphore can expire under load, so it
# runs on its own after the main pass.
cancel_test=headlessCancellationAfterWorkClosesAndDoesNotPublish

echo "== swift test"
swift test --jobs 2 --skip "$cancel_test" "$@"
if [[ "$(uname -s)" == "Darwin" ]]; then
    echo "== swift test (isolated cancellation test)"
    swift test --skip-build --jobs 2 --filter "$cancel_test"
fi
