#!/usr/bin/env bash
# Migration parity (#20): the released baseline against this checkout.
#
# Usage: bash Tools/Migration/run.sh [baseline git ref, default 1.1.0]
#
# Builds swift-math from the baseline ref (a git worktree) and from this checkout,
# runs the native golden gate of this platform on this checkout (FreeType goldens
# on Linux, CoreText ledgers on macOS) and the renderer tests, and compares the SVG
# output of both builds (Tools/Migration/compare.py).
set -euo pipefail
baseline="${1:-1.1.0}"
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo"
work="${RUNNER_TEMP:-$(mktemp -d)}/swift-math-migration"
mkdir -p "$work"
git fetch --quiet --depth 1 origin "refs/tags/$baseline:refs/tags/$baseline" 2>/dev/null || true
rm -rf "$work/baseline-src"
git worktree add --force --detach "$work/baseline-src" "$baseline"
trap 'git worktree remove --force "$work/baseline-src" || true' EXIT
swift build -c release --package-path "$work/baseline-src" --scratch-path "$work/base" --product swift-math
swift build -c release --scratch-path "$work/migrated" --product swift-math
swift package --scratch-path "$work/migrated" show-dependencies | grep -i typography
status=0
if [ "$(uname)" = Linux ]; then
    swift build -c release --scratch-path "$work/migrated" --product FreeTypeCoverageProbe
    "$work/migrated/release/FreeTypeCoverageProbe" Tools/Coverage/corpus.jsonl "$work/results.jsonl" "$(nproc 2>/dev/null || echo 4)"
    for target in native-katex-fonts native-opentype native-ibm-plex; do
        python3 Tools/Coverage/golden.py "$work/results.jsonl" --target "$target" || status=1
    done
    swift test --scratch-path "$work/migrated-debug" --filter 'SwiftMathFreeTypeTests|SwiftMathNativeLinuxTests' || status=1
else
    python3 Tools/Coverage/native.py || status=1
    swift test --scratch-path "$work/migrated-debug" --filter 'SwiftMathNativeTests' || status=1
fi
python3 Tools/Migration/render.py "$work/base/release/swift-math" "$work/migrated/release/swift-math" "$work/render.json"
expected=()
# Recorded output changes of M3 on Core Text (ADR 0005); Linux has none.
[ "$(uname)" = Darwin ] && expected=(--expected Tools/Migration/expected-coretext.txt)
python3 Tools/Migration/compare.py "$work/render.json" "${expected[@]}" --identical stix plex | tee "$work/compare.md"
[ "${PIPESTATUS[0]}" = 0 ] || status=1
exit $status
