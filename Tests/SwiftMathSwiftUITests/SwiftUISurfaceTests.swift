import XCTest
import SwiftUI
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import CryptoKit
import SwiftMathModel
import SwiftMathContractFixtures
import SwiftMathNativeContractFixtures
import SwiftMathQuartz
import SwiftMathSwiftUI

final class SwiftUISurfaceTests: XCTestCase {
    func testVectorSurfaceSizeAndLightDarkForeground() throws {
        try MainActor.assumeIsolated {
            let fonts = try PinnedKaTeXFontFixture()
            defer { try? fonts.close() }
            let artifact = try QuartzRenderer.pdf(ContractFixtures.radicalBaselineDisplayList(),
                                                   fonts: fonts, scale: 2, padding: 4)
            // The provider is closed before SwiftUI ever draws. Only vector bytes cross.
            try fonts.close()
            var previousAlpha: [UInt8]?
            for scheme in [ColorScheme.light, .dark] {
                let view = RenderedFormulaView(artifact, accessibilityLabel: "Drawing fixture")
                    .environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                let image = try XCTUnwrap(renderer.cgImage)
                try writeEvidence(image, name: scheme == .dark ? "swiftui-dark" : "swiftui-light")
                XCTAssertEqual(image.width, 188)
                XCTAssertEqual(image.height, 136)
                let pixels = try rgba(image)
                let solid = stride(from: 0, to: pixels.count, by: 4).filter { pixels[$0 + 3] > 128 }
                XCTAssertGreaterThan(solid.count, 100)
                let alphas = stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
                if let previousAlpha { XCTAssertEqual(alphas, previousAlpha) }
                previousAlpha = alphas
                var environment = EnvironmentValues()
                environment.colorScheme = scheme
                let expectedAlpha = Double(Color.primary.resolve(in: environment).opacity) * 255
                XCTAssertEqual(Double(alphas.max() ?? 0), expectedAlpha, accuracy: 2)
                guard !solid.isEmpty else { continue }
                let mean = solid.map { Double(pixels[$0]) * 255 / Double(pixels[$0 + 3]) }
                    .reduce(0, +) / Double(solid.count)
                if scheme == .dark { XCTAssertGreaterThan(mean, 180) }
                else { XCTAssertLessThan(mean, 80) }
            }
        }
    }

    func testActualFirstAndLastBaselineAlignment() throws {
        try MainActor.assumeIsolated {
            let fonts = try PinnedKaTeXFontFixture()
            defer { try? fonts.close() }
            let artifact = try QuartzRenderer.pdf(ContractFixtures.radicalBaselineDisplayList(),
                                                  fonts: fonts, scale: 2, padding: 3)
            for alignment in [VerticalAlignment.firstTextBaseline, .lastTextBaseline] {
                let renderer = ImageRenderer(content:
                    HStack(alignment: alignment, spacing: 0) {
                        Color.red.frame(width: 2, height: 2).alignmentGuide(alignment) { _ in 1 }
                        RenderedFormulaView(artifact, accessibilityLabel: "Baseline fixture")
                    })
                renderer.scale = 1
                let image = try XCTUnwrap(renderer.cgImage)
                try writeEvidence(image, name: alignment == .firstTextBaseline ? "swiftui-first-baseline" : "swiftui-last-baseline")
                XCTAssertEqual(image.width, 94)
                XCTAssertEqual(image.height, 66)
                let pixels = try rgba(image)
                let redRows = (0..<image.height).filter { y in
                    let offset = y * image.width * 4
                    return pixels[offset] > 200 && pixels[offset + 1] < 80 && pixels[offset + 3] > 200
                }
                // The red marker spans top-down y=52..53 around baseline y=53.
                XCTAssertEqual(redRows, [52, 53])
            }
        }
    }

    func testOutcomeBindingAndExplicitDrawingAvailability() throws {
        try MainActor.assumeIsolated {
            let fonts = try PinnedKaTeXFontFixture()
            defer { try? fonts.close() }
            let list = try ContractFixtures.radicalBaselineDisplayList()
            let request = try LayoutRequest(notation: ContractFixtures.notation(fixtureID: "g00-f03"),
                profile: list.profile, nominalSize: DrawingPoints(20), resources: list.resources)
            let layout = try LayoutResult(request: request, displayList: list)
            let artifact = try QuartzRenderer.pdf(list, fonts: fonts)
            let ready = try MathFormulaView(outcome: .laidOut(layout), artifact: artifact,
                                            accessibilityDescription: "Manual drawing")
            XCTAssertEqual(ready.drawingCapability, .supported)
            XCTAssertEqual(try MathFormulaView(outcome: .laidOut(layout),
                accessibilityDescription: "Pending drawing").drawingCapability, .unverified)
            XCTAssertEqual(try MathFormulaView(outcome: .notImplemented,
                accessibilityDescription: "Unavailable").drawingCapability, .notImplemented)
            XCTAssertThrowsError(try MathFormulaView(outcome: .notImplemented, artifact: artifact,
                accessibilityDescription: "Unrelated"))
            let other = try QuartzRenderer.pdf(ContractFixtures.glyphRuleDisplayList(), fonts: fonts)
            XCTAssertThrowsError(try MathFormulaView(outcome: .laidOut(layout), artifact: other,
                accessibilityDescription: "Wrong list"))
            let diagnostic = Diagnostic(code: .resourceMismatch, severity: .error, component: .drawing,
                sourceProfile: .katex019, message: "Exact font unavailable")
            let failed = try MathFormulaView(outcome: .laidOut(layout), accessibilityDescription: "Failed",
                                              drawDiagnostics: [diagnostic])
            XCTAssertEqual(failed.diagnostics, [diagnostic])
            XCTAssertThrowsError(try MathFormulaView(outcome: .laidOut(layout), artifact: artifact,
                accessibilityDescription: "Failed", drawDiagnostics: [diagnostic]))
        }
    }
}

private func writeEvidence(_ image: CGImage, name: String) throws {
    guard let directory = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/quartz" }) else { return }
    let url = URL(fileURLWithPath: directory).appendingPathComponent(name + ".png")
    let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL,
        UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    XCTAssertTrue(CGImageDestinationFinalize(destination))
    if ProcessInfo.processInfo.environment["SWIFT_MATH_CAPTURE_CONTEXT"] == "1" {
        var metadata = imageDescriptor(image)
        metadata["imageDescriptorID"] = try descriptorID(image)
        metadata["originalPNG"] = name + ".png"
        metadata["originalPNGSHA256"] = captureHash(try Data(contentsOf: url))
        metadata["OS"] = ProcessInfo.processInfo.operatingSystemVersionString
        metadata["processID"] = ProcessInfo.processInfo.processIdentifier
        metadata["argv"] = ProcessInfo.processInfo.arguments
        metadata["mainThread"] = Thread.isMainThread
        metadata["callerEnvironment"] = ProcessInfo.processInfo.environment.filter {
            ["DEVELOPER_DIR", "SDKROOT", "CLANG_MODULE_CACHE_PATH", "SWIFTPM_MODULECACHE_OVERRIDE",
             "PACKAGE_RESOURCE_BUNDLE_PATH", "SWIFT_MATH_TEST_OUTPUT", "SWIFT_MATH_CAPTURE_CONTEXT",
             "SWIFT_MATH_TESTED_SOURCE"].contains($0.key)
        }
        metadata["frameworks"] = Bundle.allFrameworks.filter {
            ["com.apple.SwiftUI", "com.apple.SwiftUICore", "com.apple.CoreGraphics", "com.apple.CoreText", "com.apple.ImageIO"]
                .contains($0.bundleIdentifier ?? "")
        }.map { ["bundleIdentifier": $0.bundleIdentifier ?? "unavailable",
                 "version": $0.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unavailable",
                 "path": $0.bundleURL.path] }
        if let bytes = image.dataProvider?.data as Data? {
            try writeCapture(bytes, to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".cgdata.bin"))
        }
        try writeCapture(try JSONSerialization.data(withJSONObject: metadata, options: [.prettyPrinted, .sortedKeys]),
            to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".image-context.json"))
    }
}

private func rgba(_ image: CGImage) throws -> [UInt8] {
    let context = try XCTUnwrap(CGContext(data: nil, width: image.width, height: image.height,
        bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let pixels = Array(UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self),
                                         count: image.width * image.height * 4))
    if ProcessInfo.processInfo.environment["SWIFT_MATH_CAPTURE_CONTEXT"] == "1",
       let directory = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/quartz" }) {
        let rgbaBytes = Data(pixels), alphaBytes = Data(stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] })
        let id = try descriptorID(image), rgbaHash = captureHash(rgbaBytes)
        let prefix = "extraction-" + id + "-" + rgbaHash
        let root = URL(fileURLWithPath: directory)
        try writeCapture(rgbaBytes, to: root.appendingPathComponent(prefix + ".rgba.bin"))
        try writeCapture(alphaBytes, to: root.appendingPathComponent(prefix + ".alpha.bin"))
        let metadata: [String: Any] = ["imageDescriptorID": id, "rgbaSHA256": rgbaHash,
            "alphaSHA256": captureHash(alphaBytes), "width": image.width, "height": image.height,
            "bitsPerComponent": 8, "bytesPerRow": image.width * 4,
            "bitmapInfo": CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue,
            "colorSpace": "CGColorSpaceCreateDeviceRGB", "rowsAndBytes": "exact original test extraction, no rerender"]
        try writeCapture(try JSONSerialization.data(withJSONObject: metadata, options: [.prettyPrinted, .sortedKeys]),
            to: root.appendingPathComponent(prefix + ".json"))
    }
    return pixels
}

private func captureHash(_ bytes: Data) -> String {
    SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
}

private func imageDescriptor(_ image: CGImage) -> [String: Any] {
    let bytes = image.dataProvider?.data as Data?
    return ["width": image.width, "height": image.height, "bitsPerComponent": image.bitsPerComponent,
        "bitsPerPixel": image.bitsPerPixel, "bytesPerRow": image.bytesPerRow,
        "bitmapInfo": image.bitmapInfo.rawValue, "alphaInfo": image.alphaInfo.rawValue,
        "colorSpaceName": image.colorSpace?.name.map { $0 as String } ?? "unavailable",
        "colorSpaceModel": image.colorSpace.map { Int($0.model.rawValue) } ?? -1,
        "CGDataSHA256": bytes.map(captureHash) ?? "unavailable", "CGDataBytes": bytes?.count ?? 0]
}

private func descriptorID(_ image: CGImage) throws -> String {
    captureHash(try JSONSerialization.data(withJSONObject: imageDescriptor(image), options: [.sortedKeys]))
}

private func writeCapture(_ bytes: Data, to url: URL) throws {
    if FileManager.default.fileExists(atPath: url.path) {
        guard try Data(contentsOf: url) == bytes else {
            throw NSError(domain: "D09.evidenceCollision", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Preserve differing existing capture: " + url.lastPathComponent])
        }
    } else { try bytes.write(to: url, options: .withoutOverwriting) }
}
