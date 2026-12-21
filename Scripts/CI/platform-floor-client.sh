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
# Client code written for 1.0 must keep compiling within 1.x (see the file).
cp "$repo/Tests/Fixtures/LegacyClient/LegacyClient.swift" "$work/Sources/FloorClient/"

portable_products='"SwiftMathML", "SwiftMathNative", "SwiftMathLanguageService", "SwiftMathEditing", "SwiftMathReference", "SwiftMathTypst", "SwiftMathOMML", "SwiftMathODF"'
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
import SwiftMathML

public func floorClientMathML(_ tex: String) throws -> MathMLDocument {
    try MathMLEngine().render(tex, mode: .display, budgets: EngineBudgets())
}
SOURCE
cat > "$work/Sources/FloorClient/FloorClientEditor.swift" <<'SOURCE'
import SwiftMathLanguageService

/// The editor support on every platform.
public func floorClientEditor(_ tex: String) -> Int {
    let service = MathLanguageService(mode: .display, options: RenderOptions())
    let length = tex.utf16.count
    let problems = service.diagnostics(in: tex).map { ($0.range, $0.severity, $0.message) }
    let suggestions = service.completions(in: tex, at: length)?.suggestions.map { ($0.label, $0.snippet) } ?? []
    _ = (service.signatureHelp(in: tex, at: length)?.activeParameter, service.hover(in: tex, at: 0)?.markdown)
    return problems.count + suggestions.count + service.tokens(in: tex).count
}
SOURCE
cat > "$work/Sources/FloorClient/FloorClientReference.swift" <<'SOURCE'
import SwiftMathEditing
import SwiftMathReference

/// The editing logic and the documentation's examples on every platform.
public func floorClientReference(_ tex: String) -> Int {
    let editing = FormulaEditing(mode: .display)
    let underlines = FormulaEditing.underlines(editing.problems(in: tex)).map(\.range)
    let examples = ReferenceCatalogue.katexDocumentation.examples(using: #"\frac"#).map(\.source)
    return underlines.count + examples.count + editing.highlights(in: tex).count
}
SOURCE
cat > "$work/Sources/FloorClient/FloorClientTypst.swift" <<'SOURCE'
import SwiftMathTypst

/// The Typst export and its font presets on every platform.
public func floorClientTypst(_ tex: String) throws -> String {
    let document = try TypstEngine().render(tex, mode: .display, policy: .approximate)
    _ = (document.fidelity, document.tag, document.diagnostics.map(\.message), TypstEngine.typstVersion)
    return TypstFontPreset.ibmPlex.preamble + "\n" + document.markup
}
SOURCE
cat > "$work/Sources/FloorClient/FloorClientOMML.swift" <<'SOURCE'
import SwiftMathOMML

/// The OMML export for Word documents on every platform.
public func floorClientOMML(_ tex: String) throws -> String {
    let document = try OMMLEngine().render(tex, mode: .display, policy: .approximate, links: true)
    _ = (document.fidelity, document.tag, document.linkTarget, document.diagnostics.map(\.message), OMMLDocument.namespaces)
    return document.oMathPara ?? document.oMath
}
SOURCE
cat > "$work/Sources/FloorClient/FloorClientODF.swift" <<'SOURCE'
import SwiftMathODF

/// The OpenDocument formula export for ODF documents on every platform.
public func floorClientODF(_ tex: String) throws -> String {
    let document = try ODFEngine().render(tex, mode: .display, policy: .approximate, links: true)
    _ = (document.fidelity, document.tag, document.linkTarget, document.mathML, document.starMath,
         document.diagnostics.map(\.message), ODFDocument.mediaType, ODFDocument.namespace)
    return document.contentXML
}
SOURCE
cat > "$work/Sources/FloorClient/FloorClientDrawing.swift" <<'SOURCE'
import Foundation
import SwiftMathNative

/// The same public drawing API on every platform.
public func floorClientSVG(_ tex: String) throws -> Data {
    let result = try FormulaRenderer().render(.init(tex: tex, mode: .display, output: .svg(.ibmPlex)))
    _ = (result.viewport?.baselineY, result.metrics?.ascent, result.font, result.mediaType)
    return result.data
}
SOURCE
cat > "$work/Sources/FloorClient/FloorClientNative.swift" <<'SOURCE'
#if canImport(Darwin)
import SwiftUI
import SwiftMathNative
import SwiftMathSwiftUI

/// Referencing the native entry points forces the full native closure to link.
public func floorClientPDF(_ tex: String) throws -> RenderedFormula? {
    let request = RenderRequest(tex: tex, mode: .inline, output: .pdf(.stixTwo), pointSize: 17,
                                  foreground: RGBAColor(red: 0, green: 0, blue: 0))
    do {
        return try FormulaRenderer(fontResources: .packaged).render(request).renderedFormula
    } catch let failure as FormulaFailure {
        _ = (failure.stage, failure.message, failure.diagnostics.map(\.message))
        throw failure
    }
}

@MainActor public func floorClientView(_ artifact: RenderedFormula) -> some View {
    RenderedFormulaView(artifact, accessibilityLabel: "formula")
}

@MainActor public func floorClientMathView(_ tex: String) -> some View {
    MathView(tex, mode: .display, font: .kaTeXFonts, pointSize: 17)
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
