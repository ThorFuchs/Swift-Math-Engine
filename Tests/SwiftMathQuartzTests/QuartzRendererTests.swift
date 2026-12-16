import XCTest
import CoreGraphics
import CoreText
import PDFKit
import ImageIO
import UniformTypeIdentifiers
import SwiftMathModel
import SwiftMathNativeContracts
import SwiftMathContractFixtures
import SwiftMathNativeContractFixtures
import SwiftMathQuartz

final class QuartzRendererTests: XCTestCase {
    func testViewportPreservesAdvanceOverhangAndBaseline() throws {
        let list = try ContractFixtures.radicalBaselineDisplayList()
        let v = try RenderedFormula.Viewport(metrics: list.metrics, scale: 2, padding: 3)
        XCTAssertEqual(v.mathBounds, CGRect(x: -6, y: -5, width: 43, height: 30))
        XCTAssertEqual(v.size, CGSize(width: 92, height: 66))
        XCTAssertEqual(v.baseline, CGPoint(x: 15, y: 53))
        XCTAssertEqual(v.scaledAdvance, 64)
        XCTAssertEqual(v.scaledAscent, 50)
        XCTAssertEqual(v.scaledDescent, 10)
        XCTAssertEqual(v.scaledMathAxis, 8)
        XCTAssertEqual(CGPoint(x: -6, y: 25).applying(v.transform(to: .topLeftYDown)), CGPoint(x: 3, y: 3))
        XCTAssertEqual(CGPoint.zero.applying(v.transform(to: .bottomLeftYUp)), CGPoint(x: 15, y: 13))
        for scale in [0, -1, Double.infinity, Double.nan] {
            XCTAssertThrowsError(try RenderedFormula.Viewport(metrics: list.metrics, scale: scale))
        }
        XCTAssertThrowsError(try RenderedFormula.Viewport(metrics: list.metrics, padding: -1))
        XCTAssertThrowsError(try RenderedFormula.Viewport(metrics: list.metrics, scale: .greatestFiniteMagnitude))
    }

    func testReleasedFixturesDrawWithExactFontReceipts() throws {
        let fonts = try PinnedKaTeXFontFixture()
        defer { try? fonts.close() }
        for list in try [ContractFixtures.glyphRuleDisplayList(), ContractFixtures.radicalBaselineDisplayList()] {
            let bitmap = try Bitmap(width: 240, height: 280)
            let viewport = try RenderedFormula.Viewport(metrics: list.metrics, scale: 4, padding: 12)
            let receipt = try QuartzRenderer.draw(list, in: bitmap.context, fonts: fonts, viewport: viewport,
                coordinates: .topLeftYDown, foreground: CGColor(gray: 0, alpha: 1))
            XCTAssertEqual(receipt.displayList, list)
            XCTAssertEqual(receipt.operationCount, list.operations.count)
            XCTAssertFalse(receipt.fontUses.isEmpty)
            XCTAssertTrue(receipt.fontUses.allSatisfy { $0.resource == list.resources.fonts[0] })
            XCTAssertGreaterThan(bitmap.nontransparentPixelCount, 250)
            if case .manualContractFixture = receipt.displayList.producer {} else { XCTFail("Lost fixture producer") }
        }
    }

    func testCoordinatesAndBackingScaleAgreeWithoutChangingGeometry() throws {
        let fonts = try PinnedKaTeXFontFixture()
        defer { try? fonts.close() }
        let list = try ContractFixtures.radicalBaselineDisplayList()
        let viewport = try RenderedFormula.Viewport(metrics: list.metrics, scale: 2, padding: 4)
        let down = try Bitmap(width: 94, height: 68)
        let up = try Bitmap(width: 94, height: 68)
        up.context.translateBy(x: 0, y: viewport.size.height)
        up.context.scaleBy(x: 1, y: -1)
        try QuartzRenderer.draw(list, in: down.context, fonts: fonts, viewport: viewport,
                               coordinates: .topLeftYDown, foreground: CGColor(gray: 0, alpha: 1))
        try QuartzRenderer.draw(list, in: up.context, fonts: fonts, viewport: viewport,
                               coordinates: .bottomLeftYUp, foreground: CGColor(gray: 0, alpha: 1))
        XCTAssertEqual(down.bytes, up.bytes)
        let backing = try Bitmap(width: 94, height: 68)
        backing.context.scaleBy(x: 2, y: 2)
        try QuartzRenderer.draw(list, in: backing.context, fonts: fonts,
            viewport: RenderedFormula.Viewport(metrics: list.metrics, padding: 2), coordinates: .topLeftYDown,
            foreground: CGColor(gray: 0, alpha: 1))
        XCTAssertEqual(down.bytes, backing.bytes)
        XCTAssertEqual(list.metrics.advance.value, 32)
    }

    func testRulesPathsTransformOrderAndClipInPixels() throws {
        let base = try ContractFixtures.radicalBaselineDisplayList()
        let fonts = try PinnedKaTeXFontFixture()
        defer { try? fonts.close() }
        let list = try DisplayList(profile: base.profile, resources: base.resources, metrics: base.metrics,
            producer: .manualContractFixture(id: "D.execution-unit.v1"), operations: [
                .pushState,
                .transform(.init(a: 1, b: 0, c: 0, d: 1, translation: point(4, 3))),
                .transform(.init(a: 2, b: 0, c: 0, d: 2, translation: point(0, 0))),
                .clip(rect(0, 0, 4, 4)), .fillRule(rect(-5, -5, 20, 20), node: nil), .popState,
                .fillPath([.move(point(20, 1)), .cubic(control1: point(20, 7), control2: point(26, 7),
                    end: point(26, 1)), .line(point(20, 1)), .close], node: nil)
            ])
        let bitmap = try Bitmap(width: 100, height: 80)
        try QuartzRenderer.draw(list, in: bitmap.context, fonts: fonts,
            viewport: RenderedFormula.Viewport(metrics: list.metrics, scale: 2), coordinates: .topLeftYDown,
            foreground: CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        if let directory = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/quartz" }) {
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            try savePNG(bitmap.context, to: URL(fileURLWithPath: directory).appendingPathComponent("clip-cubic.png"))
        }
        // x'=4+2*x, y'=3+2*y. Viewport maps x -> 2*x+12, y -> 50-2*y.
        XCTAssertEqual(bitmap.alpha(x: 24, y: 36), 255)
        XCTAssertEqual(bitmap.alpha(x: 18, y: 36), 0)
        XCTAssertEqual(bitmap.alpha(x: 38, y: 36), 0)
        XCTAssertGreaterThan(bitmap.alpha(x: 58, y: 45), 0) // cubic filled interior
        XCTAssertEqual(bitmap.bytes[(36 * 100 + 24) * 4], 255) // supplied red paint
    }

    func testCallerStateAndPathRestoredOnSuccessAndThrow() throws {
        let list = try ContractFixtures.glyphRuleDisplayList()
        let fonts = try PinnedKaTeXFontFixture()
        defer { try? fonts.close() }
        let bitmap = try Bitmap(width: 100, height: 100)
        let context = bitmap.context
        context.translateBy(x: 2, y: 3)
        context.textMatrix = CGAffineTransform(scaleX: 1.2, y: 1.4)
        context.textPosition = CGPoint(x: 9, y: 11)
        context.addRect(CGRect(x: 70, y: 70, width: 10, height: 10))
        let ctm = context.ctm, text = context.textMatrix, position = context.textPosition
        let path = context.path?.boundingBoxOfPath
        let viewport = try RenderedFormula.Viewport(metrics: list.metrics)
        try QuartzRenderer.draw(list, in: context, fonts: fonts, viewport: viewport,
                               coordinates: .topLeftYDown, foreground: CGColor(gray: 0, alpha: 1))
        XCTAssertEqual(context.ctm, ctm)
        XCTAssertEqual(context.textMatrix, text)
        XCTAssertEqual(context.textPosition, position)
        XCTAssertEqual(context.path?.boundingBoxOfPath, path)
        let failing = FailingProvider(base: fonts)
        XCTAssertThrowsError(try QuartzRenderer.draw(list, in: context, fonts: failing, viewport: viewport,
            coordinates: .topLeftYDown, foreground: CGColor(gray: 0, alpha: 1)))
        XCTAssertEqual(context.ctm, ctm)
        XCTAssertEqual(context.textMatrix, text)
        XCTAssertEqual(context.textPosition, position)
        XCTAssertEqual(context.path?.boundingBoxOfPath, path)
    }

    func testMismatchedClosureAndClosedProviderFailBeforePainting() throws {
        let list = try ContractFixtures.glyphRuleDisplayList()
        let fonts = try PinnedKaTeXFontFixture()
        let bitmap = try Bitmap(width: 100, height: 100)
        let viewport = try RenderedFormula.Viewport(metrics: list.metrics)
        let mismatch = try FontClosure(resolution: list.resources.resolution, fonts: list.resources.fonts,
                                       stage: .observed)
        let wrong = try DisplayList(profile: list.profile, resources: mismatch, metrics: list.metrics,
                                    producer: list.producer, operations: list.operations)
        XCTAssertThrowsError(try QuartzRenderer.draw(wrong, in: bitmap.context, fonts: fonts, viewport: viewport,
            coordinates: .topLeftYDown, foreground: CGColor(gray: 0, alpha: 1)))
        try fonts.close()
        XCTAssertThrowsError(try QuartzRenderer.draw(list, in: bitmap.context, fonts: fonts, viewport: viewport,
            coordinates: .topLeftYDown, foreground: CGColor(gray: 0, alpha: 1)))
        XCTAssertEqual(bitmap.nontransparentPixelCount, 0)
        XCTAssertThrowsError(try QuartzRenderer.pdf(list, fonts: fonts))
    }

    func testBadFontCallbacksAndReceiptsProduceSharedDiagnostics() throws {
        let list = try ContractFixtures.glyphRuleDisplayList()
        let fonts = try PinnedKaTeXFontFixture()
        defer { try? fonts.close() }
        for mode in [FaultProvider.Mode.skipped, .twice, .wrongSize, .wrongReceipt] {
            let bitmap = try Bitmap(width: 100, height: 100)
            XCTAssertThrowsError(try QuartzRenderer.draw(list, in: bitmap.context,
                fonts: FaultProvider(base: fonts, mode: mode), viewport: RenderedFormula.Viewport(metrics: list.metrics),
                coordinates: .topLeftYDown, foreground: CGColor(gray: 0, alpha: 1))) { error in
                guard let error = error as? QuartzDrawingError else { return XCTFail("Unstructured error: \(error)") }
                let diagnostic = error.diagnostic(sourceProfile: .katex019)
                XCTAssertEqual(diagnostic.code, .resourceMismatch)
                XCTAssertEqual(diagnostic.component, .drawing)
                XCTAssertEqual(diagnostic.severity, .error)
            }
            XCTAssertEqual(bitmap.nontransparentPixelCount, 0)
        }
    }

    func testPDFHasSameListPageBoundsAndExtractableFixtureDigits() throws {
        let fonts = try PinnedKaTeXFontFixture()
        defer { try? fonts.close() }
        let list = try ContractFixtures.glyphRuleDisplayList()
        let artifact = try QuartzRenderer.pdf(list, fonts: fonts, scale: 2, padding: 4)
        let document = try XCTUnwrap(PDFDocument(data: artifact.data))
        XCTAssertEqual(document.pageCount, 1)
        XCTAssertEqual(document.page(at: 0)?.bounds(for: .mediaBox), CGRect(x: 0, y: 0, width: 88, height: 108))
        XCTAssertTrue(document.string?.contains("1") == true)
        XCTAssertTrue(document.string?.contains("2") == true)
        XCTAssertEqual(artifact.receipt.displayList, list)
        XCTAssertEqual(artifact.receipt.fontUses[0].pointSize.value, 20) // external scale, unchanged font size
    }

    func testVectorPDFMatchesDirectRasterAndWritesOptInEvidence() throws {
        let fonts = try PinnedKaTeXFontFixture()
        defer { try? fonts.close() }
        let specimens = try [("glyph-rule", ContractFixtures.glyphRuleDisplayList()),
                             ("radical-baseline", ContractFixtures.radicalBaselineDisplayList())]
        for (name, list) in specimens {
            let artifact = try QuartzRenderer.pdf(list, fonts: fonts, scale: 4, padding: 12)
            let viewport = artifact.viewport
            let direct = try Bitmap(width: Int(viewport.size.width), height: Int(viewport.size.height))
            let replay = try Bitmap(width: direct.width, height: direct.height)
            try QuartzRenderer.draw(list, in: direct.context, fonts: fonts, viewport: viewport,
                coordinates: .topLeftYDown, foreground: CGColor(gray: 0, alpha: 1))
            let provider = try XCTUnwrap(CGDataProvider(data: artifact.data as CFData))
            let document = try XCTUnwrap(CGPDFDocument(provider))
            let page = try XCTUnwrap(document.page(at: 1))
            replay.context.translateBy(x: 0, y: viewport.size.height)
            replay.context.scaleBy(x: 1, y: -1)
            replay.context.drawPDFPage(page)
            let a = direct.bytes, b = replay.bytes
            let alphaDifference = stride(from: 3, to: a.count, by: 4)
                .reduce(0.0) { $0 + abs(Double(a[$1]) - Double(b[$1])) }
            // Font hinting can differ between PDF replay and direct CoreText.
            XCTAssertLessThan(alphaDifference / Double(direct.width * direct.height * 255), 0.03)
            if let directory = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/quartz" }) {
                let root = URL(fileURLWithPath: directory, isDirectory: true)
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
                try artifact.data.write(to: root.appendingPathComponent(name + ".pdf"))
                try savePNG(direct.context, to: root.appendingPathComponent(name + "-direct.png"))
                try savePNG(replay.context, to: root.appendingPathComponent(name + "-pdf.png"))
            }
        }
    }
}

private func savePNG(_ context: CGContext, to url: URL) throws {
    let image = try XCTUnwrap(context.makeImage())
    let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL,
        UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    XCTAssertTrue(CGImageDestinationFinalize(destination))
}

private final class FailingProvider: NativeFontAccess {
    let base: PinnedKaTeXFontFixture
    var calls = 0
    var closure: FontClosure { base.closure }
    init(base: PinnedKaTeXFontFixture) { self.base = base }
    func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
                          body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        calls += 1
        if calls == 2 { throw ContractError.invalid("Injected execution failure after preflight") }
        return try base.withVerifiedFont(id, pointSize: pointSize, body: body)
    }
    func close() throws {}
}

private final class FaultProvider: NativeFontAccess {
    enum Mode { case skipped, twice, wrongSize, wrongReceipt }
    let base: PinnedKaTeXFontFixture
    let mode: Mode
    var closure: FontClosure { base.closure }
    init(base: PinnedKaTeXFontFixture, mode: Mode) { self.base = base; self.mode = mode }
    func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
                          body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        let wrongSize = try DrawingPoints(pointSize.value + 1)
        switch mode {
        case .skipped:
            return try FontUseReceipt(requested: closure.fonts[0], actual: closure.fonts[0],
                requestedSize: pointSize, actualSize: pointSize, providerRevision: "D.fault-test")
        case .twice:
            return try base.withVerifiedFont(id, pointSize: pointSize) { font in try body(font); try body(font) }
        case .wrongSize: return try base.withVerifiedFont(id, pointSize: wrongSize, body: body)
        case .wrongReceipt:
            _ = try base.withVerifiedFont(id, pointSize: pointSize, body: body)
            return try FontUseReceipt(requested: closure.fonts[0], actual: closure.fonts[0],
                requestedSize: wrongSize, actualSize: wrongSize, providerRevision: "D.fault-test")
        }
    }
    func close() throws {}
}

private func point(_ x: Double, _ y: Double) throws -> MathPoint {
    try MathPoint(x: DrawingPoints(x), y: DrawingPoints(y))
}
private func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) throws -> MathRect {
    try MathRect(origin: point(x, y), width: DrawingPoints(w), height: DrawingPoints(h))
}

private final class Bitmap {
    let context: CGContext
    let width: Int
    let height: Int
    init(width: Int, height: Int) throws {
        self.width = width; self.height = height
        context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
        // Simulate a downward-Y host (SwiftUI), rather than a raw upward-Y bitmap.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
    }
    var bytes: [UInt8] { Array(UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self), count: width * height * 4)) }
    func alpha(x: Int, y: Int) -> UInt8 { bytes[(y * width + x) * 4 + 3] }
    var nontransparentPixelCount: Int {
        let snapshot = bytes
        return stride(from: 3, to: snapshot.count, by: 4).filter { snapshot[$0] > 0 }.count
    }
}
