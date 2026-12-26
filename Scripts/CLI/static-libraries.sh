#!/bin/sh
# Collects the static C libraries of the finished Linux program from Alpine Linux, which
# builds them for musl, as Swift's static Linux SDK needs them. Runs in an Alpine container
# with network access and writes to the directory given:
#
#   docker run --rm -v "$PWD:/swift-math" alpine:3.22 sh /swift-math/Scripts/CLI/static-libraries.sh /swift-math/.build/static-libraries
#
# package_cli.py reads lib/pkgconfig there.
set -eu
output=$1
apk add --quiet --no-cache gcc musl-dev \
  cairo-dev cairo-static pixman-static fontconfig-dev fontconfig-static freetype-dev freetype-static \
  harfbuzz-dev harfbuzz-static graphite2-static libpng-static zlib-static expat-static brotli-static bzip2-static
work=$(mktemp -d)
mkdir -p "$output/lib/pkgconfig" "$output/include"
for name in cairo pixman-1 fontconfig freetype harfbuzz graphite2 png16 z expat brotlidec brotlicommon bz2; do
  mkdir "$work/$name"
  cd "$work/$name"
  ar x "/usr/lib/lib$name.a"
  [ "$(ls | wc -l)" -eq "$(ar t "/usr/lib/lib$name.a" | wc -l)" ] || { echo "lib$name.a has two members of one name"; exit 1; }
  # Alpine ships some objects as GCC's intermediate code only, which no other linker reads.
  # Its own compiler finishes them, one by one, so that the linker still takes only what it needs.
  for object in *; do
    if readelf -sW "$object" | grep -q __gnu_lto_slim; then
      gcc -w -O2 -flto=1 -r -nostdlib -flinker-output=nolto-rel "$object" -o "$work/native.o"
      mv "$work/native.o" "$object"
    fi
  done
  # D: no times or owners in the archive.
  rm -f "$output/lib/lib$name.a"
  ar rcsD "$output/lib/lib$name.a" *
done
cp -R /usr/include/cairo /usr/include/fontconfig /usr/include/freetype2 /usr/include/harfbuzz "$output/include/"
# Name every library a program must link; SwiftPM does not read the private ones for a static link.
for package in cairo fontconfig freetype2 harfbuzz; do
  sed -e 's#^prefix=.*#prefix=${pcfiledir}/../..#' -e '/^Requires.private/d' "/usr/lib/pkgconfig/$package.pc" \
    >"$output/lib/pkgconfig/$package.pc"
done
apk list --installed 2>/dev/null | sed 's/ .*{\(.*\)} .*/ \1/' |
  grep -E '^(cairo|pixman|fontconfig|freetype|harfbuzz|graphite2|libpng|zlib|expat|libexpat|brotli|bzip2)-static-' |
  sort >"$output/versions.txt"
cat "$output/versions.txt"
