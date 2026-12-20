#!/usr/bin/env bash
# Builds the DocC documentation of the library products from the compiler's
# symbol graphs and the catalogs in Sources/<Module>/<Module>.docc. Warnings
# (an unresolved link, a missing topic) fail the build.
#
# Usage: Scripts/CI/docs.sh [output directory]
# The archives go to the output directory, by default $RUNNER_TEMP/docs or a
# fresh temporary directory: one <Module>.doccarchive per product.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo"
out="${1:-${RUNNER_TEMP:-$(mktemp -d)}/docs}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if [[ "$(uname -s)" == "Darwin" ]]; then
    modules=(SwiftMathML SwiftMathNative SwiftMathSwiftUI SwiftMathLanguageService SwiftMathEditing SwiftMathReference SwiftMathTypst SwiftMathOMML SwiftMathODF)
    docc=(xcrun docc)
else
    modules=(SwiftMathML SwiftMathNative SwiftMathLanguageService SwiftMathEditing SwiftMathReference SwiftMathTypst SwiftMathOMML SwiftMathODF)
    docc=(docc)
fi

log="$(swift package dump-symbol-graph --minimum-access-level public 2>&1)" || { echo "$log"; exit 1; }
graphs="$(sed -n 's/^Files written to //p' <<<"$log" | tail -1)"
[[ -d "$graphs" ]] || { echo "$log"; echo "error: no symbol graphs" >&2; exit 1; }

mkdir -p "$out"
for module in "${modules[@]}"; do
    mkdir -p "$work/$module"
    cp "$graphs/$module".symbols.json "$work/$module/"
    cp "$graphs/$module"@*.symbols.json "$work/$module/" 2>/dev/null || true
    echo "== $module"
    "${docc[@]}" convert "Sources/$module/$module.docc" \
        --fallback-display-name "$module" --fallback-bundle-identifier "swiftmath.$module" \
        --additional-symbol-graph-dir "$work/$module" \
        --output-path "$out/$module.doccarchive" \
        --warnings-as-errors
done
echo "documentation in $out"
