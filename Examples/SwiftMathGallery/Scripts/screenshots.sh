#!/usr/bin/env bash
# Takes the README's screenshots of the gallery in an iPad simulator, in light
# and dark appearance: Docs/Images/gallery/<scene>-<appearance>.png at the
# repository root. Needs a Mac with Xcode 27 and an iOS 27 simulator runtime;
# the simulator needs no screen-recording permission.
#
#   bash Examples/SwiftMathGallery/Scripts/screenshots.sh
#
# DEVICE_TYPE picks the simulated device by identifier (default: the newest
# 13-inch iPad Pro). The simulator takes about 3 GB of free disk space.
set -euo pipefail

root="$(cd "$(dirname "$0")/../../.." && pwd)"
out="$root/Docs/Images/gallery"
work="$(mktemp -d)"
scenes=(home examples chemistry compare playground inspector)
bundle=de.thorfuchs.MathGallery

device_type="${DEVICE_TYPE:-$(xcrun simctl list devicetypes | grep -o 'com\.apple\.CoreSimulator\.SimDeviceType\.iPad-Pro-13-inch[^)]*' | sort -V | tail -1)}"
[[ -n "$device_type" ]] || { echo "No 13-inch iPad Pro simulator; set DEVICE_TYPE." >&2; exit 1; }
runtime="$(xcrun simctl list runtimes | sed -n 's/^iOS 27.* - \(com\.apple\.CoreSimulator\.SimRuntime\.iOS-27[^ ]*\)$/\1/p' | tail -1)"
[[ -n "$runtime" ]] || { echo "No iOS 27 simulator runtime." >&2; exit 1; }

udid="$(xcrun simctl create "SwiftMath Gallery screenshots" "$device_type" "$runtime")"
cleanup() { xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true; xcrun simctl delete "$udid" >/dev/null 2>&1 || true; rm -rf "$work"; }
trap cleanup EXIT

echo "Building for $device_type ($runtime)"
xcodebuild -project "$root/Examples/SwiftMathGallery/App/SwiftMathGallery.xcodeproj" -scheme "SwiftMath Gallery" \
    -configuration Release -destination "id=$udid" -derivedDataPath "$work/build" \
    CODE_SIGNING_ALLOWED=NO -quiet build
app="$(find "$work/build/Build/Products" -maxdepth 2 -name '*.app' -path '*iphonesimulator*' | head -1)"

xcrun simctl boot "$udid"
xcrun simctl bootstatus "$udid" -b >/dev/null
# An English region for the status bar's date too; it takes effect on the next boot.
xcrun simctl spawn "$udid" defaults write -g AppleLocale en_US
xcrun simctl spawn "$udid" defaults write -g AppleLanguages -array en
xcrun simctl shutdown "$udid"
xcrun simctl boot "$udid"
xcrun simctl bootstatus "$udid" -b >/dev/null
xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 >/dev/null
xcrun simctl install "$udid" "$app"

mkdir -p "$out"
for appearance in light dark; do
    # The system appearance colours the status bar; the app takes its own
    # from -GalleryAppearance, which holds whatever the simulator does.
    xcrun simctl ui "$udid" appearance "$appearance"
    for scene in "${scenes[@]}"; do
        xcrun simctl terminate "$udid" "$bundle" >/dev/null 2>&1 || true
        xcrun simctl launch "$udid" "$bundle" -GalleryScene "$scene" -GalleryAppearance "$appearance" \
            -AppleLanguages "(en)" -AppleLocale en_US >/dev/null
        # The first renders and the glass settle within a few seconds.
        sleep "${SETTLE:-8}"
        xcrun simctl io "$udid" screenshot --type=png "$out/$scene-$appearance.png" >/dev/null
        echo "  $scene-$appearance.png"
    done
done
echo "Wrote ${#scenes[@]} scenes in two appearances to $out"
