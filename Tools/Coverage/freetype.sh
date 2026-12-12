#!/usr/bin/env bash
# Linux native gate. Renders every input of Tools/Coverage/corpus.jsonl through the
# FreeType, HarfBuzz and Cairo engine on all three backends and compares the drawing
# of every accepted input with the native golden files that the macOS CoreText gate
# records (golden.py). Both engines read the same pinned fonts; FreeType reports ink
# as CoreText does (stored glyf box for TrueType, control box for CFF), so the
# goldens hold on both platforms.
#
# Usage: bash Tools/Coverage/freetype.sh
# Needs a Swift toolchain plus FreeType, HarfBuzz, Cairo and pkg-config (Linux only).
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo"
work="${RUNNER_TEMP:-$(mktemp -d)}/swift-math-freetype"
mkdir -p "$work"
swift build -c release --product FreeTypeCoverageProbe
threads="$(nproc 2>/dev/null || echo 4)"
"$(swift build -c release --show-bin-path)/FreeTypeCoverageProbe" Tools/Coverage/corpus.jsonl "$work/results.jsonl" "$threads"
status=0
for target in native-katex-fonts native-opentype native-ibm-plex; do
    python3 Tools/Coverage/golden.py "$work/results.jsonl" --target "$target" || status=1
done
exit $status
