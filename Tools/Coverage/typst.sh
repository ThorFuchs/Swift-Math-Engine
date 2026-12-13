#!/usr/bin/env bash
# Typst export gate. Exports every input of Tools/Coverage/corpus.jsonl through the
# public TypstMathEngine, compiles every output with the pinned Typst CLI and only its
# embedded fonts, and compares the result with Docs/Coverage/ledger-typst.json and the
# golden corpus Docs/Coverage/golden/typst.txt (typst.py, golden.py, ADR 0002).
#
# Usage: bash Tools/Coverage/typst.sh [--update]
#   --update  rewrite the ledger and the golden corpus from this run instead of checking them
# Needs a Swift toolchain, Python 3 and curl. TYPST names a Typst CLI to use instead of
# the pinned download, which exists for x86_64 Linux only; its version must still be
# TypstMathEngine.typstVersion.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo"
work="${RUNNER_TEMP:-$(mktemp -d)}/swift-math-typst"
mkdir -p "$work"
version=0.15.1
sha256=a6d077d0a95eed5a2eba715b2dae06be954f624ccbf85758a03f389ded33118c
typst="${TYPST:-}"
if [ -z "$typst" ]; then
  archive="$work/typst-$version.tar.xz"
  curl -fsSL --retry 4 -o "$archive" \
    "https://github.com/typst/typst/releases/download/v$version/typst-x86_64-unknown-linux-musl.tar.xz"
  echo "$sha256  $archive" | sha256sum -c -
  mkdir -p "$work/typst"
  tar -xJf "$archive" -C "$work/typst" --strip-components=1
  typst="$work/typst/typst"
fi
swift build -c release --product TypstCoverageProbe
"$(swift build -c release --show-bin-path)/TypstCoverageProbe" Tools/Coverage/corpus.jsonl "$work/results.jsonl"
status=0
python3 Tools/Coverage/typst.py "$work/results.jsonl" --typst "$typst" "$@" || status=1
python3 Tools/Coverage/golden.py "$work/results.jsonl" --target typst "$@" || status=1
exit $status
