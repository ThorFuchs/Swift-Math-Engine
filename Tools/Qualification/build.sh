#!/usr/bin/env bash
# Builds the qualification probes with the current Xcode for the floor systems
# and packs them, with their resource bundles, into one archive.
#
#   bash Tools/Qualification/build.sh macos <archive.tar.gz>
#   bash Tools/Qualification/build.sh ios-simulator <archive.tar.gz>
#
# The package declares macOS 15 and iOS 18, so the binaries are built for those
# floors; the script prints the minimum system recorded in each binary.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
platform="${1:?platform: macos or ios-simulator}" archive="${2:?archive path}"
cd "$repo"
case "$platform" in
  macos) args=(--scratch-path .build/qualification-macos) ;;
  ios-simulator)
    # The default build system code-signs the resource bundles, which it cannot
    # do for a command-line product on iOS; the native one leaves them as plain
    # folders, which is all Bundle.module needs next to the executable.
    args=(--scratch-path .build/qualification-ios-simulator --build-system native --triple arm64-apple-ios18.0-simulator
          --sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)") ;;
  *) echo "unknown platform $platform" >&2; exit 2 ;;
esac
probes=(CoverageProbe NativeCoverageProbe RuntimeQualificationProbe)
for probe in "${probes[@]}"; do
  swift build -c release --product "$probe" "${args[@]}"
done
bin="$(swift build -c release --show-bin-path "${args[@]}")"
stage="$(mktemp -d)"
for probe in "${probes[@]}"; do
  cp "$bin/$probe" "$stage/"
  echo "$probe:"; xcrun vtool -show-build "$stage/$probe" | grep -E 'platform|minos'
done
# Bundle.module finds each resource bundle next to the executable.
cp -R "$bin"/*.bundle "$stage/"
mkdir -p "$(dirname "$archive")"
tar -C "$stage" -czf "$archive" .
echo "packed $(ls "$stage" | wc -l | tr -d ' ') entries into $archive"
