#!/usr/bin/env bash
# OpenDocument formula gate. Exports every input of Tools/Coverage/corpus.jsonl through
# the public ODFEngine, validates every output against the W3C MathML 3 schema and the
# exporter's closed vocabulary, embeds the fixtures in a text document checked against
# the OpenDocument 1.4 schema, lets LibreOffice read every StarMath annotation, and
# compares the result with Docs/Coverage/ledger-odf.json and the golden corpus
# Docs/Coverage/golden/odf.txt (odf.py, golden.py, ADR 0004).
#
# Usage: bash Tools/Coverage/odf.sh [--update]
#   --update  rewrite the ledger and the golden corpus from this run instead of checking them
# Needs a Swift toolchain, Python 3 with lxml, curl and LibreOffice (soffice with the
# Math module; Debian and Ubuntu: libreoffice-math). ODF_NO_LIBREOFFICE=1 skips the
# LibreOffice check. The schemas are pinned by commit or URL and SHA-256; ODF_SCHEMAS
# names a directory that already holds them.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo"
work="${RUNNER_TEMP:-$(mktemp -d)}/swift-math-odf"
mkdir -p "$work"
fetch() { # url sha256 file
  curl -fsSL --retry 4 -o "$3" "$1"
  local actual
  actual="$(sha256sum "$3" | cut -d' ' -f1)"
  if [ "$actual" != "$2" ]; then
    echo "odf: $1 has SHA-256 $actual, expected $2" >&2
    exit 1
  fi
}
schemas="${ODF_SCHEMAS:-}"
if [ -z "$schemas" ]; then
  schemas="$work/schemas"
  mkdir -p "$schemas"
  commit=b3921bdb4e1a4a40071ae174d18d19321a466c5f
  base="https://raw.githubusercontent.com/w3c/mathml-schema/$commit/mathml3/rng"
  while read -r sum name; do
    fetch "$base/$name" "$sum" "$schemas/$name"
  done <<'SUMS'
333ebedf134a0f4579632b52d0555cbb66e62f0e23b7b5a6874ac42f2daa3ee4 mathml3.rng
f50511995a6035177a6a1d368fffaf621f4124e31b78871d96464bc6c1a6ff5a mathml3-common.rng
e8e57dd905da190967fafcef83bdcd57da0f3abefe9b55db8bb117c3c7c77b3b mathml3-content.rng
fa6f07d60eca2ca82f3b1beba4ccdc13875766d963383ec6b070e113459bf626 mathml3-presentation.rng
15685143a185d8ad1ca0025b2b1b5ea4df76afd5260becaa6f84a9398e0cef95 mathml3-strict-content.rng
SUMS
  fetch https://docs.oasis-open.org/office/OpenDocument/v1.4/os/schemas/OpenDocument-v1.4-schema.rng \
    4034ec6be29205d5fc1ee5f42468ac6ef824287b3aba6d9289032af4fafbda7f "$schemas/OpenDocument-v1.4-schema.rng"
fi
office=(--libreoffice)
if [ "${ODF_NO_LIBREOFFICE:-}" = 1 ]; then office=(); fi
swift build -c release --product ODFCoverageProbe
"$(swift build -c release --show-bin-path)/ODFCoverageProbe" Tools/Coverage/corpus.jsonl "$work/results.jsonl"
status=0
python3 Tools/Coverage/odf.py "$work/results.jsonl" --schemas "$schemas" "${office[@]}" "$@" || status=1
python3 Tools/Coverage/golden.py "$work/results.jsonl" --target odf "$@" || status=1
exit $status
