#!/usr/bin/env bash
# KaTeX 0.19.1 coverage gate. Renders every input of Tools/Coverage/corpus.jsonl
# through the public MathMLEngine and compares the result with
# Docs/Coverage/ledger.json. Fails when coverage regresses, and also when it
# grows without the ledger being updated in the same change.
#
# Usage: bash Tools/Coverage/run.sh [--update]
#   --update  rewrite the ledger from this run instead of checking it
# Needs only a Swift toolchain. Regenerating the corpus also needs node; see
# Tools/Coverage/README.md.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo"
work="${RUNNER_TEMP:-$(mktemp -d)}/swift-math-coverage"
mkdir -p "$work"
swift build -c release --product CoverageProbe
"$(swift build -c release --show-bin-path)/CoverageProbe" Tools/Coverage/corpus.jsonl "$work/results.jsonl"
python3 Tools/Coverage/ledger.py "$work/results.jsonl" "$@"
