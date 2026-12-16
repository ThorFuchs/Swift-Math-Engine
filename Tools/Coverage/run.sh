#!/usr/bin/env bash
# KaTeX 0.19.1 coverage gate. Renders every input of Tools/Coverage/corpus.jsonl
# through the public MathMLEngine and compares the result with
# Docs/Coverage/ledger.json. Fails when coverage regresses, and also when it
# grows without the ledger being updated in the same change. Fails too when an
# input of Tools/Coverage/rejected.jsonl, which KaTeX rejects, is accepted. Then compares the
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
# COVERAGE_PROBE names a probe built elsewhere and PROBE_LAUNCH a command that runs
# it, for runtime qualification on an older system (Tools/Qualification/README.md).
probe="${COVERAGE_PROBE:-}"
if [ -z "$probe" ]; then
  swift build -c release --product CoverageProbe
  probe="$(swift build -c release --show-bin-path)/CoverageProbe"
fi
# shellcheck disable=SC2086 # PROBE_LAUNCH is a command with its arguments
${PROBE_LAUNCH:-} "$probe" "$repo/Tools/Coverage/corpus.jsonl" "$work/results.jsonl"
${PROBE_LAUNCH:-} "$probe" "$repo/Tools/Coverage/rejected.jsonl" "$work/rejected.jsonl"
status=0
python3 Tools/Coverage/ledger.py "$work/results.jsonl" "$@" || status=1
python3 Tools/Coverage/rejected.py "$work/rejected.jsonl" "$@" || status=1
python3 Tools/Coverage/golden.py "$work/results.jsonl" "$@" || status=1
exit $status
