#!/usr/bin/env bash
# Builds SwiftMath Gallery for the Mac and packs it into a disk image:
# build/SwiftMath-Gallery-<VERSION>.dmg at the repository root.
#
#   VERSION=1.0.1 bash Examples/SwiftMathGallery/Scripts/make-dmg.sh
#
# With a Developer ID Application certificate in the keychain and TEAM_ID set,
# the app and the image are signed with it (hardened runtime, secure timestamp).
# With NOTARY_KEY (path of an App Store Connect API key, .p8), NOTARY_KEY_ID and
# NOTARY_ISSUER also set, the image is notarized and the ticket stapled, so it
# opens on any Mac without a warning. Without TEAM_ID the app is signed ad hoc,
# for a trial build that opens only with Control-click > Open.
# REQUIRE_NOTARIZATION=1 makes a missing notary key, a rejected submission or a
# failed Gatekeeper check an error, so that such an image is never distributed.
#
# Needs Xcode 27; the app runs on macOS 27 and later.
set -euo pipefail

# ROOT: the checkout to build (default: the one this script is in).
root="${ROOT:-$(cd "$(dirname "$0")/../../.." && pwd)}"
version="${VERSION:?Set VERSION, such as 1.0.1}"
build_number="${BUILD_NUMBER:-$(date -u +%Y%m%d%H%M)}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
out="$root/build"
dmg="$out/SwiftMath-Gallery-$version.dmg"
project="$root/Examples/SwiftMathGallery/App/SwiftMathGallery.xcodeproj"
mkdir -p "$out"

common=(-project "$project" -scheme "SwiftMath Gallery" -configuration Release
        MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build_number" ENABLE_HARDENED_RUNTIME=YES)

if [[ -n "${TEAM_ID:-}" ]]; then
    echo "Archiving, signed with Developer ID ($TEAM_ID)"
    xcodebuild archive "${common[@]}" -destination 'generic/platform=macOS' \
        -archivePath "$work/Gallery.xcarchive" \
        DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" \
        OTHER_CODE_SIGN_FLAGS="--timestamp" -quiet
    cat > "$work/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Developer ID Application</string>
  <key>teamID</key><string>$TEAM_ID</string>
</dict></plist>
PLIST
    xcodebuild -exportArchive -archivePath "$work/Gallery.xcarchive" \
        -exportOptionsPlist "$work/ExportOptions.plist" -exportPath "$work/export" -quiet
    app="$(find "$work/export" -maxdepth 1 -name '*.app' | head -1)"
else
    echo "Building, signed ad hoc (no TEAM_ID)"
    xcodebuild build "${common[@]}" -destination 'generic/platform=macOS' \
        -derivedDataPath "$work/build" CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= -quiet
    app="$(find "$work/build/Build/Products/Release" -maxdepth 1 -name '*.app' | head -1)"
fi
codesign --verify --deep --strict "$app"

# The image: the app beside a link to /Applications, to drag it there.
stage="$work/dmg"
mkdir -p "$stage"
ditto "$app" "$stage/$(basename "$app")"
ln -s /Applications "$stage/Applications"
rm -f "$dmg"
hdiutil create -volname "SwiftMath Gallery $version" -srcfolder "$stage" -fs HFS+ -format UDZO -ov "$dmg" >/dev/null

if [[ "${REQUIRE_NOTARIZATION:-}" == 1 && ( -z "${TEAM_ID:-}" || -z "${NOTARY_KEY:-}" ) ]]; then
    echo "error: REQUIRE_NOTARIZATION=1 needs TEAM_ID and NOTARY_KEY" >&2
    exit 1
fi
if [[ -n "${TEAM_ID:-}" ]]; then
    codesign --sign "Developer ID Application" --timestamp "$dmg"
    if [[ -n "${NOTARY_KEY:-}" ]]; then
        echo "Notarizing"
        notary=(--key "$NOTARY_KEY" --key-id "${NOTARY_KEY_ID:?}" --issuer "${NOTARY_ISSUER:?}")
        xcrun notarytool submit "$dmg" "${notary[@]}" --wait --timeout 30m --output-format json > "$work/notary.json"
        status="$(plutil -extract status raw -o - "$work/notary.json" 2>/dev/null || echo unknown)"
        if [[ "$status" != "Accepted" ]]; then
            id="$(plutil -extract id raw -o - "$work/notary.json" 2>/dev/null || true)"
            echo "error: notarization ended with status $status" >&2
            [[ -z "$id" ]] || xcrun notarytool log "$id" "${notary[@]}" >&2 || true
            exit 1
        fi
        xcrun stapler staple "$dmg"
        xcrun stapler validate "$dmg"
        spctl --assess --type open --context context:primary-signature --verbose "$dmg"
    fi
fi
(cd "$out" && shasum -a 256 "$(basename "$dmg")" | tee "$(basename "$dmg").sha256")
echo "Wrote $dmg"
