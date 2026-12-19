#!/usr/bin/env bash
# OMML export gate. Exports every input of Tools/Coverage/corpus.jsonl through the
# public OMMLEngine, validates every output against the ECMA-376 WordprocessingML and
# Office Math schemas plus Word's own rules, and compares the result with
# Docs/Coverage/ledger-omml.json and the golden corpus Docs/Coverage/golden/omml.txt
# (omml.py, golden.py, ADR 0003).
#
# Usage: bash Tools/Coverage/omml.sh [--update]
#   --update  rewrite the ledger and the golden corpus from this run instead of checking them
# Needs a Swift toolchain, Python 3 with lxml and curl. The schemas are the transitional
# ECMA-376 schemas as mirrored by python-docx (MIT), pinned by commit and SHA-256.
# OMML_SCHEMAS names a directory that already holds them, prepared as below.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo"
work="${RUNNER_TEMP:-$(mktemp -d)}/swift-math-omml"
mkdir -p "$work"
schemas="${OMML_SCHEMAS:-}"
if [ -z "$schemas" ]; then
  schemas="$work/schemas"
  mkdir -p "$schemas"
  commit=e45454602b53e8e572b179ccf1c91093ec9f4ed7
  base="https://raw.githubusercontent.com/python-openxml/python-docx/$commit/ref/xsd"
  while read -r sum name; do
    curl -fsSL --retry 4 -o "$schemas/$name" "$base/$name"
    echo "$sum  $schemas/$name" | sha256sum -c --quiet -
  done <<'SUMS'
41b93bd8857cc68b1e43be2806a872d736a9bdd6566900062d8fdb57d7bbb354 dml-chart.xsd
3fd0586f2637b98bb9886f0e0b67d89e1cc987c2d158cc7deb5f5b9890ced412 dml-chartDrawing.xsd
29b254ee0d10414a8504b5a08149c7baec35a60d5ff607d6b3f492aa36815f40 dml-diagram.xsd
5cb76dabd8b97d1e9308a1700b90c20139be4d50792d21a7f09789f5cccd6026 dml-lockedCanvas.xsd
0bafadbbb9fcaddc21a5382ab5c5f49bde56804b685ae4a6c70273efc0b710e6 dml-main.xsd
5d389d42befbebd91945d620242347caecd3367f9a3a7cf8d97949507ae1f53c dml-picture.xsd
bdad416b096b61d37b71603b2c949484f9070c830bdaeba93bf35e15c8900614 dml-wordprocessingDrawing.xsd
8df6a1d927bbefb091a5233bd4e872f7992f62b4065fe1f129caf4fa5da68ad7 shared-commonSimpleTypes.xsd
0d103b99a4a8652f8871552a69d42d2a3760ac6a5e3ef02d979c4273257ff6a4 shared-customXmlSchemaProperties.xsd
1e1e49c96aa5faab9d72301151044c09556182adc95c00506605ff62b24e4cb8 shared-math.xsd
12264f3c03d738311cd9237d212f1c07479e70f0cbe1ae725d29b36539aef637 shared-relationshipReference.xsd
753c5c805deb5c3d448b290ac2fb74d33b0713de6c2acb2570137c38b310bb2c wml.xsd
SUMS
  # The mirror imports the XML namespace without a location; give it a local one
  # that declares the two attributes these schemas use, so validation stays offline.
  cat > "$schemas/xml.xsd" <<'XSD'
<?xml version="1.0" encoding="UTF-8"?>
<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema" targetNamespace="http://www.w3.org/XML/1998/namespace">
  <xs:attribute name="space"><xs:simpleType><xs:restriction base="xs:NCName"><xs:enumeration value="default"/><xs:enumeration value="preserve"/></xs:restriction></xs:simpleType></xs:attribute>
  <xs:attribute name="lang" type="xs:language"/>
</xs:schema>
XSD
  sed -i 's|<xsd:import namespace="http://www.w3.org/XML/1998/namespace"/>|<xsd:import namespace="http://www.w3.org/XML/1998/namespace" schemaLocation="xml.xsd"/>|' \
    "$schemas/shared-math.xsd" "$schemas/wml.xsd"
fi
swift build -c release --product OMMLCoverageProbe
"$(swift build -c release --show-bin-path)/OMMLCoverageProbe" Tools/Coverage/corpus.jsonl "$work/results.jsonl"
status=0
python3 Tools/Coverage/omml.py "$work/results.jsonl" --schemas "$schemas" "$@" || status=1
python3 Tools/Coverage/golden.py "$work/results.jsonl" --target omml "$@" || status=1
exit $status
