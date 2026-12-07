import Foundation
import XCTest
import RhoeMathModel
import RhoeMathKaTeXResources
import RhoeMathOpenTypeResources
import RhoeMathCatalog
import RhoeMathFontData
import SwiftMathEngine
@testable import SwiftMathFreeType

final class FreeTypeOutlineTests: XCTestCase {
    private func katex() throws -> (Data, FontResource) {
        let url = try XCTUnwrap(KaTeXFontAssets.fontURL(fileName: "KaTeX_Main-Regular.ttf"))
        let resource = try FontResource(id: FontID(rawValue: "test.katex"),
            binarySHA256: SHA256Digest("d0332f52868370fd83ae7fa46470f90c8f2eab2fcf12bc4f88080b340c95a830"),
            faceIndex: 0, postScriptName: "KaTeX_Main-Regular", glyphCount: 286, unitsPerEm: 1000)
        return (try Data(contentsOf: url), resource)
    }

    func testPinnedKaTeXOutlineAndAdvance() throws {
        let (bytes, resource) = try katex()
        let face = try FreeTypeOutlineFont(bytes: bytes, resource: resource)
        let glyph = try face.glyph(for: 120)
        XCTAssertEqual(glyph.rawValue, 90)
        let observed = try face.observe(glyph: glyph, pointSize: DrawingPoints(20))
        XCTAssertEqual(observed.advance, 528)
        XCTAssertEqual(observed.inkX, 11)
        XCTAssertEqual(observed.inkY, 0)
        XCTAssertEqual(observed.inkWidth, 505)
        XCTAssertEqual(observed.inkHeight, 431)
        XCTAssertFalse(observed.path.isEmpty)
        let twice = try face.observe(glyph: glyph, pointSize: DrawingPoints(40))
        guard case let .move(point) = observed.path.first, case let .move(larger) = twice.path.first else { return XCTFail("Expected outline move") }
        XCTAssertEqual(larger.x.value, point.x.value * 2, accuracy: 1e-10)
        XCTAssertEqual(larger.y.value, point.y.value * 2, accuracy: 1e-10)
        guard case .move = observed.path.first else { return XCTFail("Expected outline to begin with move") }
        XCTAssertEqual(observed.path.last, .close)
        let space = try face.glyph(for: 32)
        let blank = try face.observe(glyph: space, pointSize: DrawingPoints(20))
        XCTAssertTrue(blank.path.isEmpty)
        XCTAssertGreaterThan(blank.advance, 0)
        try face.close()
        XCTAssertThrowsError(try face.observe(glyph: glyph, pointSize: DrawingPoints(20)))
    }

    func testPinnedSTIXOutline() throws {
        let bytes = try OpenTypeMathResources.stixData()
        let resource = try FontResource(id: FontID(rawValue: "test.stix"),
            binarySHA256: SHA256Digest("3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c"),
            faceIndex: 0, postScriptName: "STIXTwoMath-Regular", glyphCount: 6760, unitsPerEm: 1000)
        let face = try FreeTypeOutlineFont(bytes: bytes, resource: resource)
        let glyph = try face.glyph(for: 120)
        XCTAssertEqual(glyph.rawValue, 279)
        let observed = try face.observe(glyph: glyph, pointSize: DrawingPoints(20))
        XCTAssertEqual(observed.advance, 479)
        XCTAssertFalse(observed.path.isEmpty)
        XCTAssertEqual(observed.inkX, -2)
        XCTAssertEqual(observed.inkWidth, 484)
        XCTAssertEqual(observed.inkHeight, 473)
    }

    func testAlteredBytesAndInvalidGlyphAreRejected() throws {
        var (bytes, resource) = try katex()
        bytes[bytes.startIndex] ^= 1
        XCTAssertThrowsError(try FreeTypeOutlineFont(bytes: bytes, resource: resource))
        (bytes, resource) = try katex()
        let face = try FreeTypeOutlineFont(bytes: bytes, resource: resource)
        XCTAssertThrowsError(try face.observe(glyph: GlyphID(rawValue: 0), pointSize: DrawingPoints(20)))
        XCTAssertThrowsError(try face.observe(glyph: GlyphID(rawValue: 286), pointSize: DrawingPoints(20)))
    }
}

#if canImport(CoreText)
import CoreText
import CoreGraphics

extension FreeTypeOutlineTests {
    func testPinnedKaTeXMetricsMatchCoreText() throws {
        let (bytes, resource) = try katex()
        let portable = try FreeTypeOutlineFont(bytes: bytes, resource: resource)
        let glyph = try portable.glyph(for: 120)
        let observed = try portable.observe(glyph: glyph, pointSize: DrawingPoints(1000))
        let provider = try XCTUnwrap(CGDataProvider(data: bytes as CFData))
        let graphics = try XCTUnwrap(CGFont(provider))
        let font = CTFontCreateWithGraphicsFont(graphics, 1000, nil, nil)
        var native = CGGlyph(glyph.rawValue), advance = CGSize.zero
        CTFontGetAdvancesForGlyphs(font, .horizontal, &native, &advance, 1)
        let path = try XCTUnwrap(CTFontCreatePathForGlyph(font, native, nil))
        let bounds = path.boundingBoxOfPath
        XCTAssertEqual(observed.advance, advance.width, accuracy: 0.001)
        XCTAssertEqual(observed.inkX, bounds.minX, accuracy: 0.001)
        XCTAssertEqual(observed.inkY, bounds.minY, accuracy: 0.001)
        XCTAssertEqual(observed.inkWidth, bounds.width, accuracy: 0.001)
        XCTAssertEqual(observed.inkHeight, bounds.height, accuracy: 0.001)
    }
}
#endif

extension FreeTypeOutlineTests {
    func testPinnedKaTeXResourcePreparation() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let prepared = try FreeTypeKaTeXOwner(registry: registry)
        XCTAssertFalse(prepared.closure.fonts.isEmpty)
        let spaces = try prepared.prepareSharedTextSpaces()
        XCTAssertNotNil(spaces.space(for: KaTeXFace.main.fontID))
        let font = try XCTUnwrap(prepared.closure.fonts.first(where: { $0.postScriptName == "KaTeX_Main-Regular" }))
        let face = try prepared.face(for: font.id)
        XCTAssertEqual(try face.glyph(for: 120).rawValue, 90)
        try prepared.close()
    }
}

extension FreeTypeOutlineTests {
    func testSharedKaTeXLayoutProducesStandaloneSVG() throws {
        let engine = MathEngine()
        let expression = try engine.compile(#"\frac{x}{\sqrt{2}}+y^2"#)
        guard case let .macro(compilation) = expression.storage else { return XCTFail("Expected macro compilation") }
        let result = try FreeTypeSVGRenderer.kaTeX(compilation: compilation, registry: expression.registry,
                                                  pointSize: 20, padding: 2, color: (0, 0, 0, 1))
        let svg = try XCTUnwrap(String(data: result.data, encoding: .utf8))
        XCTAssertTrue(svg.contains("<svg xmlns=\"http://www.w3.org/2000/svg\""))
        XCTAssertTrue(svg.contains("<path"))
        XCTAssertTrue(svg.contains("data-font-sha256="))
        XCTAssertGreaterThan(result.width, 0)
        XCTAssertGreaterThan(result.height, 0)
        let openType = try FreeTypeSVGRenderer.openType(compilation: compilation, registry: expression.registry,
                                                      pointSize: 20, padding: 2, color: (0, 0, 0, 1))
        XCTAssertTrue(String(decoding: openType.data, as: UTF8.self).contains("<path"))
        XCTAssertGreaterThan(openType.width, 0)
        #if os(macOS)
        for (profile, portable) in [(MathLayoutProfile.kaTeXCompatible, result), (.openTypeMath, openType)] {
            var options = MathLayoutOptions(); options.profile = profile
            let native = try engine.withLayout(expression, options: options, outputs: [.svg]) { $0[0] }
            XCTAssertEqual(portable.width, native.width, accuracy: 0.05)
            XCTAssertEqual(portable.height, native.height, accuracy: 0.05)
            XCTAssertEqual(portable.baseline, native.baseline, accuracy: 0.05)
            XCTAssertEqual(portable.fonts.map(\.binarySHA256.hex), native.fonts.map(\.sha256))
        }
        #endif
    }
}
