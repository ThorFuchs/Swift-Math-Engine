#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Adapted from Swift-JSON's test_cli_program.sh; Copyright 2026 Thor Fuchs.
# Installs a packaged swift-math into an empty directory and runs it there with an empty
# environment. Needs only sh, tar, grep, sed and coreutils, so it runs in a fresh system image:
#   docker run --rm --network none -v "$PWD:/w:ro" debian:12-slim sh /w/Scripts/CLI/test_cli_program.sh /w/swift-math-….tar.gz
set -eu
archive=$1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/opt" "$work/path" "$work/data"
tar -xzf "$archive" -C "$work/opt"
set -- "$work"/opt/*
[ $# -eq 1 ] || { echo "Expected one top directory"; exit 1; }
root=$1
# Homebrew puts programs with resources on the path as a script or a link; the short name is mtc.
ln -s "$root/bin/swift-math" "$work/path/swift-math"
printf '#!/bin/sh\nexec "%s" "$@"\n' "$root/bin/swift-math" >"$work/path/mtc"
chmod +x "$work/path/mtc"
cd "$work/data"
count=0
# check NAME STATUS EXPECTED-OUTPUT PROGRAM ARGUMENT...
check() {
  name=$1 status=$2 expected=$3
  shift 3
  actual=0
  output=$(env -i "PATH=$work/path:/usr/bin:/bin" "$@" 2>"$work/stderr") || actual=$?
  if [ "$actual" -ne "$status" ] || [ "$output" != "$expected" ]; then
    echo "FAILED $name: exit $actual, output: $output"; cat "$work/stderr"; exit 1
  fi
  count=$((count + 1))
}
# starts FILE TEXT
starts() { [ "$(head -c "${#2}" "$1" | tr -d '\0')" = "$2" ] || { echo "FAILED: $1 does not start with $2"; exit 1; }; }
version=$(basename "$root" | sed 's/^swift-math-//; s/-[a-z]*-[a-z0-9_]*$//')
katex=$("$root/bin/swift-math" --version | sed 's/.*(KaTeX \(.*\) input)/\1/')
check version 0 "swift-math $version (KaTeX $katex input)" swift-math --version
check short-name 0 "swift-math $version (KaTeX $katex input)" mtc --version
check version-json 0 "{\"name\":\"swift-math\",\"version\":\"$version\",\"katexVersion\":\"$katex\"}" mtc --version --json
mtc=$work/path/mtc
"$mtc" capabilities --json | grep -q '"exitStatuses"'
for shell in bash zsh fish; do "$mtc" completions $shell | grep -q mtc; done
printf '\\frac{a}{b}\n' >formula.tex
check check 0 '' mtc check formula.tex
check typst 0 '$ frac(a, b) $' mtc render formula.tex --format typst --display
check omml 0 '' mtc render formula.tex --format omml -o formula.omml
starts formula.omml '<m:oMath>'
check odf 0 '' mtc render formula.tex --format odf -o formula.odf
starts formula.odf '<math '
check mathml 0 '' mtc render formula.tex --format mathml --stylesheet formula.css -o formula.mathml
grep -q '<mfrac' formula.mathml
[ -s formula.css ]
# Drawing needs the fonts in the resource bundles and, on Linux, the linked-in libraries.
printf '\\text{area }\\pi r^2 = \\int_0^1 \\sqrt{x}\\,dx\n' >drawing.tex
for font in katex stix plex; do
  for format in svg png pdf; do
    check "$format-$font" 0 '' mtc render drawing.tex --format $format --font $font --display --no-system-fonts -o $font.$format
  done
  starts $font.svg '<svg'
  starts $font.pdf '%PDF-'
  [ "$(head -c 4 $font.png | tail -c 3)" = PNG ]
done
check link 0 '' swift-math render drawing.tex --format svg --font stix --display --no-system-fonts -o linked.svg
[ "$(cat stix.svg)" = "$(cat linked.svg)" ] || { echo "FAILED: the linked program draws something else"; exit 1; }
# With installed fonts allowed, a system without any still gives an answer: drawn, or status 3.
printf '\\text{\350\251\246}\n' >fallback.tex
fallback=0
env -i "PATH=/usr/bin:/bin" "$mtc" render fallback.tex --format svg -o fallback.svg 2>"$work/stderr" || fallback=$?
[ $fallback -eq 0 ] || [ $fallback -eq 3 ] || { echo "FAILED font fallback: exit $fallback"; cat "$work/stderr"; exit 1; }
printf '\\frac{a' >broken.tex
check invalid 2 '' mtc check broken.tex
check usage 2 '' mtc render formula.tex
[ -s "$root/LICENSE" ] && [ -s "$root/NOTICE" ] && [ -s "$root/Licenses/Swift-Fonts/LICENSE" ]
echo "CLI_PROGRAM passed checks=$count fallback=$fallback version=$version system=$(uname -sm)"
