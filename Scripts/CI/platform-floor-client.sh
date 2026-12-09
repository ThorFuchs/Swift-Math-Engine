#!/usr/bin/env bash
# Builds an external consumer that declares the engine's supported deployment
# floors (macOS 15, iOS 18) and depends on this checkout by path.
#
#   Linux:  resolves and builds every portable product.
#   macOS:  additionally builds every native product for macOS 15 and, unless
#           SKIP_IOS=1, for the generic iOS Simulator with the iOS 18 floor.
#
# A dependency that declares a higher floor than its consumer fails resolution
# with "requires minimum platform version", so a green run is the downstream
# guarantee that SwiftUI-MD and other macOS 15 / iOS 18 clients rely on.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
work="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/platform-floor-client"
rm -rf "$work"
mkdir -p "$work/Sources/FloorClient"

portable_products='"SwiftMathTeX", "SwiftMathMathML", "SwiftMathStructural", "SwiftMathLayout", "SwiftMathFontData", "SwiftMathOpenTypeResources", "SwiftMathKaTeXResources"'
native_products='"SwiftMathNative", "SwiftMathQuartz", "SwiftMathSwiftUI"'

cat > "$work/Package.swift" <<MANIFEST
// swift-tools-version: 6.0
import PackageDescription

var products: [Target.Dependency] = [$(sed -E 's/"([A-Za-z]+)"/.product(name: "\1", package: "Swift-Math-Engine")/g' <<<"$portable_products")]
#if os(macOS)
products += [$(sed -E 's/"([A-Za-z]+)"/.product(name: "\1", package: "Swift-Math-Engine")/g' <<<"$native_products")]
#endif

let package = Package(
    name: "FloorClient",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "FloorClient", targets: ["FloorClient"])],
    dependencies: [.package(name: "Swift-Math-Engine", path: "$repo")],
    targets: [.target(name: "FloorClient", dependencies: products)],
    swiftLanguageModes: [.v6]
)
MANIFEST

cat > "$work/Sources/FloorClient/FloorClient.swift" <<'SOURCE'
import SwiftMathTeX
import SwiftMathMathML
import SwiftMathStructural
import SwiftMathLayout
import SwiftMathFontData
import SwiftMathOpenTypeResources
import SwiftMathKaTeXResources
#if canImport(Darwin)
import SwiftMathNative
import SwiftMathQuartz
import SwiftMathSwiftUI

/// Referencing the native entry point forces the full native closure to link.
public func floorClientEngine() -> HeadlessEngine { HeadlessEngine() }
#endif
SOURCE

cd "$work"
echo "== Package.swift"; cat Package.swift
echo "== Host build (floors: macOS 15 / iOS 18)"
swift build -v 2>&1 | tee build.log

if [[ "$(uname -s)" == "Darwin" ]]; then
    # The engine's own modules must be compiled for the macOS 15 floor, not a
    # newer one inherited from somewhere else in the graph.
    if ! grep -Eq -- '(^| )-target [a-z0-9_]+-apple-macosx?15\.0 ' build.log; then
        echo "error: no compile step targeted macOS 15.0" >&2
        exit 1
    fi
    if grep -Eq -- '(^| )-target [a-z0-9_]+-apple-macosx?(1[6-9]|[2-9][0-9])' build.log; then
        echo "error: a module was compiled for a deployment target above macOS 15" >&2
        exit 1
    fi
    if [[ "${SKIP_IOS:-0}" != "1" ]]; then
        echo "== iOS Simulator build (floor: iOS 18)"
        xcodebuild -scheme FloorClient -destination 'generic/platform=iOS Simulator' \
            -derivedDataPath "$work/ios-derived" CODE_SIGNING_ALLOWED=NO build 2>&1 | tee ios-build.log
        grep -Eq -- '(^| )-target [a-z0-9_]+-apple-ios18\.0-simulator ' ios-build.log || {
            echo "error: no compile step targeted the iOS 18.0 simulator" >&2
            exit 1
        }
    fi
fi
echo "Platform floor client: OK"
