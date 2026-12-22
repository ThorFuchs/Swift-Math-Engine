#!/usr/bin/env bash
# Builds the DocC documentation of the library products from the compiler's
# symbol graphs and the catalogs in Sources/<Module>/<Module>.docc. Warnings
# (an unresolved link, a missing topic) fail the build.
#
# Usage: Scripts/CI/docs.sh [output directory]
# The archives go to the output directory, by default $RUNNER_TEMP/docs or a
# fresh temporary directory: one <Module>.doccarchive per product, and
# modules.txt with the modules built, one per line.
#
# Optional environment, used by the documentation site (Scripts/Docs/site.sh):
#   DOCS_SOURCE        another checkout to document, such as a release tag.
#                      A catalog that checkout does not contain is skipped;
#                      in this repository a missing catalog fails the build.
#   DOCS_HOSTING_BASE  the site's path prefix, such as Swift-Math-Engine. Each
#                      archive is then served from <prefix>/<Module>/.
#   DOCS_SOURCE_URL    a GitHub blob URL of the documented commit; symbol
#                      pages then link to their declaration.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source_dir="$(cd "${DOCS_SOURCE:-$repo}" && pwd)"
cd "$source_dir"
out="${1:-${RUNNER_TEMP:-$(mktemp -d)}/docs}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if [[ "$(uname -s)" == "Darwin" || -n "${DOCS_APPLE_GRAPHS:-}" || -n "${DOCS_APPLE_CATALOGS:-}" ]]; then
    modules=(SwiftMathML SwiftMathNative SwiftMathSwiftUI SwiftMathLanguageService SwiftMathEditing SwiftMathReference SwiftMathTypst SwiftMathOMML SwiftMathODF)
else
    modules=(SwiftMathML SwiftMathNative SwiftMathLanguageService SwiftMathEditing SwiftMathReference SwiftMathTypst SwiftMathOMML SwiftMathODF)
fi
docc=(docc)
if [[ "$(uname -s)" == "Darwin" ]]; then docc=(xcrun docc); fi

log="$(swift package dump-symbol-graph --minimum-access-level public 2>&1)" || { echo "$log"; exit 1; }
graphs="$(sed -n 's/^Files written to //p' <<<"$log" | tail -1)"
[[ -d "$graphs" ]] || { echo "$log"; echo "error: no symbol graphs" >&2; exit 1; }

if [[ -n "${DOCS_APPLE_GRAPHS:-}" ]]; then
    python3 "$repo/Scripts/Docs/apple-graphs.py" restore "$source_dir" "$DOCS_APPLE_GRAPHS" "$work/apple"
fi

mkdir -p "$out"
if [[ -n "${DOCS_APPLE_CATALOGS:-}" ]]; then
    python3 "$repo/Scripts/Docs/apple-graphs.py" catalogs "$source_dir" "$DOCS_APPLE_CATALOGS" "$DOCS_PREVIOUS_RELEASE" "$out"
fi
: > "$out/modules.txt"
for module in "${modules[@]}"; do
    if [[ ! -d "Sources/$module/$module.docc" && "$source_dir" != "$repo" ]]; then
        echo "== $module: no catalog in $source_dir, skipped"
        continue
    fi
    if [[ -n "${DOCS_APPLE_CATALOGS:-}" && ( "$module" == SwiftMathNative || "$module" == SwiftMathSwiftUI ) ]]; then
        echo "== $module from identical release inputs at $DOCS_PREVIOUS_RELEASE"
        echo "$module" >> "$out/modules.txt"
        continue
    fi
    options=()
    if [[ -n "${DOCS_HOSTING_BASE:-}" ]]; then
        options+=(--transform-for-static-hosting --hosting-base-path "$DOCS_HOSTING_BASE/$module")
    fi
    if [[ -n "${DOCS_SOURCE_URL:-}" ]]; then
        options+=(--source-service github --source-service-base-url "$DOCS_SOURCE_URL" --checkout-path "$source_dir")
    fi
    mkdir -p "$work/$module"
    inputs="$graphs"
    if [[ -n "${DOCS_APPLE_GRAPHS:-}" && ( "$module" == SwiftMathNative || "$module" == SwiftMathSwiftUI ) ]]; then
        inputs="$work/apple"
    fi
    cp "$inputs/$module".symbols.json "$work/$module/"
    cp "$inputs/$module"@*.symbols.json "$work/$module/" 2>/dev/null || true
    echo "== $module"
    "${docc[@]}" convert "Sources/$module/$module.docc" \
        --fallback-display-name "$module" --fallback-bundle-identifier "swiftmath.$module" \
        --additional-symbol-graph-dir "$work/$module" \
        --output-path "$out/$module.doccarchive" \
        ${options[@]+"${options[@]}"} \
        --warnings-as-errors
    echo "$module" >> "$out/modules.txt"
done
echo "documentation in $out"
