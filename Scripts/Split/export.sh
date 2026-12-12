#!/usr/bin/env bash
# Copies the public paths (Scripts/Split/public-paths.txt) of the current
# checkout into an empty directory, as tracked plus untracked-but-not-ignored
# files. The result is the tree the public repository starts from.
#
# Usage: Scripts/Split/export.sh <empty destination directory>
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
dest="${1:?destination directory}"
mkdir -p "$dest"
[[ -z "$(ls -A "$dest")" ]] || { echo "error: $dest is not empty" >&2; exit 1; }
cd "$repo"
paths=()
while IFS= read -r line; do
    [[ -z "$line" || "$line" == \#* ]] || paths+=("$line")
done < Scripts/Split/public-paths.txt
git ls-files -z --cached --others --exclude-standard -- "${paths[@]}" \
    | while IFS= read -r -d '' f; do [[ -e "$f" ]] && printf '%s\0' "$f"; done \
    | tar --null -T - -cf - | tar -xf - -C "$dest"
echo "exported $(find "$dest" -type f | wc -l | tr -d ' ') files to $dest"
