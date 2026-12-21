#!/usr/bin/env bash
# Builds and checks the documentation site for one source checkout.
#
#   bash Scripts/Docs/site.sh --out DIR [--source DIR] [--mode preview|release]
#        [--tag TAG --release-url URL --release-date ISO8601] [--release-assets FILE]
#        [--expect-modules A,B,...] [--external]
#
# The scripts and page design come from this checkout (the tooling); the
# package that is documented comes from --source, by default this checkout.
# A release site documents the release tag's checkout, so that the version,
# products, articles and papers it shows are those of the release.
#
# Steps, each with the source's own code:
#   1. swift-math, built from the source, draws the formulas and export samples.
#   2. Scripts/CI/docs.sh (this checkout's) builds one DocC archive per product
#      of the source, for static hosting below /<pathPrefix>/<Module>/.
#   3. Examples/QuickStart (this checkout's) is built and run against the source.
#   4. Scripts/Docs/site.py assembles the site, Scripts/Docs/check-site.py checks it.
#
# Preview locally:  bash Scripts/Docs/site.sh --out /tmp/site
#                   python3 Scripts/Docs/serve.py /tmp/site
set -euo pipefail

tooling="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source_dir="$tooling"
out=""
mode="preview"
tag=""
release_url=""
release_date=""
release_assets=""
expect_modules=""
external=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --out) out="$2"; shift 2 ;;
        --source) source_dir="$2"; shift 2 ;;
        --mode) mode="$2"; shift 2 ;;
        --tag) tag="$2"; shift 2 ;;
        --release-url) release_url="$2"; shift 2 ;;
        --release-date) release_date="$2"; shift 2 ;;
        --release-assets) release_assets="$2"; shift 2 ;;
        --expect-modules) expect_modules="$2"; shift 2 ;;
        --external) external="--external"; shift ;;
        *) echo "unknown option $1" >&2; exit 2 ;;
    esac
done
[[ -n "$out" ]] || { echo "usage: site.sh --out DIR [options]" >&2; exit 2; }
source_dir="$(cd "$source_dir" && pwd)"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
# SITE_WORK keeps the archives and the quick start's output for a rerun of site.py.
if [[ -n "${SITE_WORK:-}" ]]; then
    work="$SITE_WORK"; rm -rf "$work"; mkdir -p "$work"
else
    work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
fi

config="$tooling/Docs/Site/site.json"
setting() { python3 -c 'import json,sys; c=json.load(open(sys.argv[1])); print(eval("c" + sys.argv[2]))' "$config" "$1"; }
prefix="$(setting '["pathPrefix"]')"
repository="$(setting '["repository"]')"
cli_product="$(setting '["cli"]["product"]')"
qs_package="$(setting '["quickStart"]["package"]')"
qs_product="$(setting '["quickStart"]["product"]')"
qs_outputs="$(setting '["quickStart"]["outputs"]')"
sha="$(git -C "$source_dir" rev-parse HEAD)"
tooling_sha="$(git -C "$tooling" rev-parse HEAD)"
echo "== Documenting $source_dir at $sha ($mode) with the tooling at $tooling_sha"
swift --version 2>&1 | head -1

echo "== 1. $cli_product from the source"
swift build -c release --product "$cli_product" --package-path "$source_dir" >"$work/cli.log" 2>&1 \
    || { cat "$work/cli.log"; exit 1; }
cli="$(swift build -c release --show-bin-path --package-path "$source_dir")/$cli_product"
"$cli" version

echo "== 2. DocC archives"
DOCS_SOURCE="$source_dir" DOCS_HOSTING_BASE="$prefix" \
    DOCS_SOURCE_URL="https://github.com/$repository/blob/$sha" \
    bash "$tooling/Scripts/CI/docs.sh" "$work/archives"

echo "== 3. $qs_package against the source"
cp -R "$tooling/$qs_package" "$work/quickstart"
rm -rf "$work/quickstart/.build" "$work/quickstart/$qs_outputs"
python3 - "$work/quickstart/Package.swift" "$source_dir" <<'EOF'
import re, sys
path, source = sys.argv[1], sys.argv[2]
text = open(path).read()
new, n = re.subn(r'path: "\.\./\.\."', f'path: "{source}"', text)
if n != 1:
    sys.exit('the quick start must depend on the package by path: "../.."')
open(path, 'w').write(new)
EOF
(cd "$work/quickstart" && swift run "$qs_product")

echo "== 4. Site"
built="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
python3 "$tooling/Scripts/Docs/site.py" --tooling "$tooling" --tooling-sha "$tooling_sha" \
    --source "$source_dir" --sha "$sha" --archives "$work/archives" --cli "$cli" \
    --quickstart-output "$work/quickstart/$qs_outputs" --out "$out" --mode "$mode" \
    --tag "$tag" --release-url "$release_url" --release-date "$release_date" \
    --release-assets "$release_assets" --build-time "$built"

echo "== 5. Checks"
check=(python3 "$tooling/Scripts/Docs/check-site.py" "$out" --source "$source_dir" --expect-sha "$sha")
[[ -n "$expect_modules" ]] && check+=(--expect-modules "$expect_modules")
[[ "$mode" == "release" ]] && check+=(--expect-version "${tag#v}")
[[ -n "$external" ]] && check+=("$external")
[[ -n "${GITHUB_STEP_SUMMARY:-}" ]] && check+=(--report "$GITHUB_STEP_SUMMARY")
"${check[@]}"
