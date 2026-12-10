#!/usr/bin/env bash
# KaTeX 0.19.1 coverage gate. Renders every input of Tools/Coverage/corpus.jsonl
# through the public MathMLEngine and compares the result with
# Docs/Coverage/ledger.json. Fails when coverage regresses, and also when it
# grows without the ledger being updated in the same change. Then compares the
# output of every accepted input with the golden corpus (golden.py, ADR 0001).
#
# Usage: bash Tools/Coverage/run.sh [--update]
#   --update  rewrite the ledger and the golden corpus from this run instead of checking them
# Needs only a Swift toolchain. Regenerating the corpus also needs node; see
# Tools/Coverage/README.md.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo"
work="${RUNNER_TEMP:-$(mktemp -d)}/swift-math-coverage"
mkdir -p "$work"
swift build -c release --product CoverageProbe
"$(swift build -c release --show-bin-path)/CoverageProbe" Tools/Coverage/corpus.jsonl "$work/results.jsonl"
status=0
python3 Tools/Coverage/ledger.py "$work/results.jsonl" "$@" || status=1
python3 Tools/Coverage/golden.py "$work/results.jsonl" "$@" || status=1
exit $status
