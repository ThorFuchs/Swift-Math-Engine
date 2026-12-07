import Foundation
import XCTest
import RhoeMathModel
import RhoeMathFontData
import RhoeMathKaTeXResources

final class KaTeXFontDataTests: XCTestCase {
    func testBundledFontInventoryAndExactFileLookup() throws {
        XCTAssertTrue(FileManager.default.fileExists(atPath: KaTeXFontAssets.inventoryURL.path))
        let inventory = try Data(contentsOf: KaTeXFontAssets.inventoryURL)
        XCTAssertFalse(inventory.isEmpty)
        XCTAssertNotNil(KaTeXFontAssets.fontURL(fileName: "KaTeX_Main-Regular.ttf"))
        XCTAssertNil(KaTeXFontAssets.fontURL(fileName: "../KaTeX_Main-Regular.ttf"))
        XCTAssertNil(KaTeXFontAssets.fontURL(fileName: "KaTeX_missing.ttf"))
    }

    func testPinnedNumericInputsAndStyleParameters() throws {
        let digit = try XCTUnwrap(KaTeXMetrics.character(49, face: .main))
        XCTAssertEqual(digit.advance, 0.5)
        XCTAssertEqual(digit.height, 0.64444)
        XCTAssertEqual(KaTeXMetrics.character(78, face: .mathItalic)?.italic, 0.10903)
        XCTAssertEqual(KaTeXParameters(style: .display).num1, 0.677)
        XCTAssertEqual(KaTeXParameters(style: .script).rule, 0.049)
        XCTAssertEqual(KaTeXParameters(style: .script).quad, 1.171)
        XCTAssertEqual(KaTeXParameters(style: .scriptScript).supDrop, 0.494)
        XCTAssertNil(KaTeXMetrics.character(0x1f642, face: .main))
    }

    func testBoundedSFNTReadsPinnedFaceAndRejectsMalformedExtents() throws {
        #if os(Linux)
        // The donor bundle accessor is qualified on macOS. Linux exercises the
        // same original, independently hash-verified font bytes from the checkout.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("Sources/RhoeMathKaTeXResources/Resources/Fonts/KaTeX_Main-Regular.ttf")
        #else
        let url = try XCTUnwrap(KaTeXFontAssets.fontURL(fileName: "KaTeX_Main-Regular.ttf"))
        #endif
        let bytes = Array(try Data(contentsOf: url))
        let identity = try SFNTIdentity(bytes: bytes)
        XCTAssertEqual(identity.unitsPerEm, 1000)
        XCTAssertEqual(identity.glyphCount, 286)
        for length in [0, 1, 2, 4, 11, 12, 100, bytes.count - 1] {
            XCTAssertThrowsError(try SFNTIdentity(bytes: Array(bytes.prefix(length))))
        }
        var damaged = bytes
        damaged[4] = 0xff; damaged[5] = 0xff // table count cannot overrun directory
        XCTAssertThrowsError(try SFNTIdentity(bytes: damaged))
        damaged = bytes
        damaged.replaceSubrange(20..<24, with: [0xff, 0xff, 0xff, 0xff]) // UInt32 offset
        XCTAssertThrowsError(try SFNTIdentity(bytes: damaged))
        damaged = bytes
        damaged.replaceSubrange(24..<28, with: [0xff, 0xff, 0xff, 0xff]) // UInt32 length
        XCTAssertThrowsError(try SFNTIdentity(bytes: damaged))
        damaged = bytes
        damaged.replaceSubrange(28..<32, with: bytes[12..<16]) // duplicate table tag
        XCTAssertThrowsError(try SFNTIdentity(bytes: damaged))
        damaged = bytes
        damaged.replaceSubrange(36..<44, with: bytes[20..<28]) // overlapping ranges
        XCTAssertThrowsError(try SFNTIdentity(bytes: damaged))
    }

    func testPreparedGlyphRejectsInvalidIDsAndGeometry() throws {
        XCTAssertThrowsError(try PreparedKaTeXGlyph(glyph: .init(rawValue: 0), inkX: 0, inkY: 0, inkWidth: 1, inkHeight: 1))
        XCTAssertThrowsError(try PreparedKaTeXGlyph(glyph: .init(rawValue: 1), inkX: .nan, inkY: 0, inkWidth: 1, inkHeight: 1))
        XCTAssertThrowsError(try PreparedKaTeXGlyph(glyph: .init(rawValue: 1), inkX: 0, inkY: 0, inkWidth: -1, inkHeight: 1))
    }
}
