#!/usr/bin/env bash
# Builds an external consumer that declares the engine's supported deployment
# floors (macOS 15, iOS 18) and depends on this checkout by path.
#
#   Linux:  resolves and builds the portable product and SwiftMathNative (drawn
#           with FreeType, HarfBuzz and Cairo) and calls their public API.
#   macOS:  builds those and SwiftMathSwiftUI for macOS 15 and, unless
#           SKIP_IOS=1, for the generic iOS Simulator with the iOS 18 floor.
#
# A dependency that declares a higher floor than its consumer fails resolution
# with "requires minimum platform version", so a green run is the downstream
# guarantee that SwiftUI-MD and other macOS 15 / iOS 18 clients rely on.
# The client is an outside package, so it sees only public declarations: a
# green build also proves that the public surface is complete enough to use.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
work="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/platform-floor-client"
rm -rf "$work"
mkdir -p "$work/Sources/FloorClient"

portable_products='"SwiftMathStructural", "SwiftMathNative"'
native_products='"SwiftMathSwiftUI"'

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
import SwiftMathStructural

public func floorClientMathML(_ tex: String) throws -> MathMLDocument {
    try MathMLEngine().render(tex, mode: .display, budgets: EngineBudgets())
}
SOURCE
cat > "$work/Sources/FloorClient/FloorClientDrawing.swift" <<'SOURCE'
import Foundation
import SwiftMathNative

/// The same public drawing API on every platform.
public func floorClientSVG(_ tex: String) throws -> Data {
    let result = try HeadlessEngine().render(.init(tex: tex, mode: .display, output: .svg(.ibmPlex)))
    _ = (result.viewport?.baselineY, result.metrics?.ascent, result.backend)
    return result.data
}
SOURCE
cat > "$work/Sources/FloorClient/FloorClientNative.swift" <<'SOURCE'
#if canImport(Darwin)
import SwiftUI
import SwiftMathNative
import SwiftMathSwiftUI

/// Referencing the native entry points forces the full native closure to link.
public func floorClientPDF(_ tex: String) throws -> QuartzPDFArtifact? {
    let request = HeadlessRequest(tex: tex, mode: .inline, output: .pdf(.openType), pointSize: 17,
                                  foreground: HeadlessColor(red: 0, green: 0, blue: 0))
    do {
        return try HeadlessEngine(openTypeResources: .packaged).render(request).nativePDF
    } catch let failure as HeadlessFailure {
        _ = (failure.stage, failure.message, failure.diagnostics.map(\.message))
        throw failure
    }
}

@MainActor public func floorClientView(_ artifact: QuartzPDFArtifact) -> some View {
    MathDisplayListView(artifact: artifact, accessibilityDescription: "formula")
}

@MainActor public func floorClientMathView(_ tex: String) -> some View {
    MathView(tex, mode: .display, backend: .kaTeXFonts, pointSize: 17)
}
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
