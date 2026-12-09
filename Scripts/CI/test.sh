#!/usr/bin/env bash
# Runs the package tests the way the SM02.4.3 qualification does, without its
# evidence and custody stages: restore the original fixtures from the in-repo
# archives, link them where the tests read them, then run `swift test`.
#
# Usage: Scripts/CI/test.sh [extra swift test arguments]
# Work files go to $RUNNER_TEMP (CI) or a fresh temporary directory. Links
# created inside the checkout are removed on exit.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo"
base="${RUNNER_TEMP:-$(mktemp -d)}/swift-math-engine-ci"
root="$base/input-root"
out="$base/output"
rm -rf "$base"
mkdir -p "$out"

links=()
cleanup() {
    # The ${links[@]+...} form keeps macOS's bash 3.2 happy when nothing was linked.
    for link in ${links[@]+"${links[@]}"}; do
        if [[ -L "$link" ]]; then rm -f "$link"; fi
    done
    # Remove only directories this script created, and only if empty.
    for lane in M02 M03 M05 M07 M12; do rmdir "Research/MathML/$lane/Evidence" 2>/dev/null || true; done
}
trap cleanup EXIT
link() { # target, link path
    [[ -e "$2" || -L "$2" ]] && { echo "error: $2 already exists" >&2; exit 1; }
    mkdir -p "$(dirname "$2")"
    ln -s "$1" "$2"
    links+=("$2")
}

echo "== Restore original fixtures"
python3 Scripts/SM02.2/restore.py --root "$root" --evidence "$out/restore"

mkdir -p "$out"/{w25,m02,m03,m05,m07,m12,m13,m25,m26}-output \
         "$out"/{lexer-audit,macro-audit,macro-public,macro-presentation,display-witness}
link "$root/Evidence" Evidence
link "$root/Research/MathML/M02/Evidence/E13-joined-primary-frameworks" \
     Research/MathML/M02/Evidence/E13-joined-primary-frameworks
for lane in M02 M03 M05 M07; do
    lower=$(tr '[:upper:]' '[:lower:]' <<<"$lane")
    link "$out/$lower-output" "Research/MathML/$lane/Evidence/output"
done
link "$root/Research/MathML/M12/Evidence/Local" Research/MathML/M12/Evidence/Local

export RHOE_ZERO_LEXER_DIR="$out/lexer-audit"
export RHOE_S2_MACRO_AUDIT_DIR="$out/macro-audit"
export RHOE_S2_MACRO_PUBLIC_MATRIX_DIR="$out/macro-public"
export RHOE_S2_MACRO_ARTIFACT_DIR="$out/macro-presentation"
export RHOE_M02_EVIDENCE_DIR="$repo/Research/MathML/M02/Evidence/output"
export RHOE_M03_EVIDENCE_DIR="$repo/Research/MathML/M03/Evidence/output"
export RHOE_M05_EVIDENCE_DIR="$repo/Research/MathML/M05/Evidence/output"
export RHOE_M07_EVIDENCE_DIR="$repo/Research/MathML/M07/Evidence/output"
export RHOE_M12_EVIDENCE_ROOT="$out/m12-output"
export RHOE_M13_EVIDENCE_ROOT="$out/m13-output"
export RHOE_M25_EVIDENCE_ROOT="$out/m25-output"
export RHOE_M26_EVIDENCE_ROOT="$out/m26-output"
export RHOE_B25_SEEDS="$repo/Launch/W25/proposals/STRUCTURAL_SEEDS.json"
export RHOE_B25_EVIDENCE_ROOT="$out/w25-output"
export SM023_FIXTURE_ROOT="$root"
export SM0232_DISPLAY_OUTPUT="$out/display-witness"

# The private input of this test is held by the owner (Docs/SM02.4.1/TestDisposition.json).
private_test=testIndependentTeXMathitRawVersusEffectiveAndExactGroupScriptRootBoundaries
# Timing-sensitive: its 15-second test semaphore can expire under load, so it
# runs on its own after the main pass (Scripts/SM02.4.2/run_partitioned_tests.sh).
cancel_test=headlessCancellationAfterWorkClosesAndDoesNotPublish

echo "== swift test"
swift test --jobs 2 --skip "$private_test" --skip "$cancel_test" "$@"
if [[ "$(uname -s)" == "Darwin" ]]; then
    echo "== swift test (isolated cancellation test)"
    swift test --skip-build --jobs 2 --filter "$cancel_test"
fi
