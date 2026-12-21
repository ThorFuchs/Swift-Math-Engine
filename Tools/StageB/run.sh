#!/usr/bin/env bash
# Stage B migration experiment (#20): glyph contours from Swift-Typography.
#
# Usage: bash Tools/StageB/run.sh <swift-typography version or checkout path>
#
# Builds swift-math twice, without and with SWIFT_MATH_TYPOGRAPHY_OUTLINES, runs
# the native golden gate of this platform on the Stage B build (FreeType goldens
# on Linux, CoreText ledgers on macOS), the renderer tests with the flag, and
# compares the SVG output of both builds (Tools/StageB/compare.py).
set -euo pipefail
typography="${1:?Swift-Typography version or local checkout path}"
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo"
work="${RUNNER_TEMP:-$(mktemp -d)}/swift-math-stage-b"
mkdir -p "$work"
export SWIFT_MATH_TYPOGRAPHY_OUTLINES=
swift build -c release --scratch-path "$work/base" --product swift-math
export SWIFT_MATH_TYPOGRAPHY_OUTLINES="$typography"
swift build -c release --scratch-path "$work/stage-b" --product swift-math
swift package --scratch-path "$work/stage-b" show-dependencies | grep -i typography
status=0
if [ "$(uname)" = Linux ]; then
    swift build -c release --scratch-path "$work/stage-b" --product FreeTypeCoverageProbe
    "$work/stage-b/release/FreeTypeCoverageProbe" Tools/Coverage/corpus.jsonl "$work/results.jsonl" "$(nproc 2>/dev/null || echo 4)"
    for target in native-katex-fonts native-opentype native-ibm-plex; do
        python3 Tools/Coverage/golden.py "$work/results.jsonl" --target "$target" || status=1
    done
    swift test --scratch-path "$work/stage-b-debug" --filter 'SwiftMathFreeTypeTests|SwiftMathNativeLinuxTests' || status=1
else
    python3 Tools/Coverage/native.py || status=1
    swift test --scratch-path "$work/stage-b-debug" --filter 'SwiftMathNativeTests' || status=1
fi
python3 Tools/StageB/render.py "$work/base/release/swift-math" "$work/stage-b/release/swift-math" "$work/render.json"
python3 Tools/StageB/compare.py "$work/render.json" --identical stix plex | tee "$work/compare.md" || status=1
exit $status
