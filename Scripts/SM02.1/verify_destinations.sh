#!/usr/bin/env bash
set -euo pipefail
root=${1:?}; cd "$root"
if command -v sha256sum >/dev/null; then hash() { sha256sum "$1" | awk '{print $1}'; }; else hash() { shasum -a 256 "$1" | awk '{print $1}'; }; fi
count=0
while IFS=$'\t' read -r donor mode oldblob oldsize oldsha dest newblob newsize newsha rule; do
  [ "$donor" = donor_path ] && continue
  [ -f "$dest" ] && [ ! -L "$dest" ]
  [ "$(git hash-object -- "$dest")" = "$newblob" ]
  [ "$(hash "$dest")" = "$newsha" ]
  [ "$(wc -c < "$dest" | tr -d ' ')" = "$newsize" ]
  [ "$(git ls-files -s -- "$dest" | awk '{print $1}')" = "$mode" ]
  count=$((count+1))
done < Docs/SM02.1/ImportLedger.tsv
[ "$count" = 141 ]
for pair in 'Sources/RhoeMath:1' 'Sources/RhoeMathModel:56' 'Sources/RhoeMathNotation:9' 'Sources/RhoeMathCatalog:54' 'Tests/RhoeMathNotationTests:5' 'Tests/RhoeMathContractTests:14' 'Tests/RhoeMathOpenTypeSharedTests:2'; do
  path=${pair%:*}; expected=${pair##*:}
  [ "$(git ls-files "$path" | wc -l | tr -d ' ')" = "$expected" ]
done
while IFS=$'\t' read -r donor mode oldblob size sha dest; do
  [ "$donor" = donor_path ] && continue
  [ -f "$dest" ] && [ ! -L "$dest" ]
  [ "$(git hash-object -- "$dest")" = "$oldblob" ]
  [ "$(hash "$dest")" = "$sha" ]
  [ "$(wc -c < "$dest" | tr -d ' ')" = "$size" ]
done < Docs/SM02.1/NoticeLedger.tsv
printf 'verified %s destination files, seven exact memberships, and 3 donor notices\n' "$count"
