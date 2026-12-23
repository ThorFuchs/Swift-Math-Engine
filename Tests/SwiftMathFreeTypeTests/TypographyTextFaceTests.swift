import XCTest
@testable import SwiftMathFreeType
import SwiftMathModel
import SwiftMathOpenTypeResources

final class TypographyTextFaceTests: XCTestCase {
    func testPinnedFacesShapeAndPreserveClusters() throws {
        for face in OpenTypeMathFace.stixTwo.textFaces {
            let data = try OpenTypeMathResources.stixTextData(face)
            let owner = try TypographyTextFace(bytes: data, face: face, size: DrawingPoints(20))
            defer { try? owner.close() }
            let run = try owner.shape("office München")
            XCTAssertEqual(run.face, try face.resource())
            XCTAssertGreaterThan(run.width, 0)
            XCTAssertGreaterThan(run.ascent, 0)
            XCTAssertGreaterThanOrEqual(run.descent, 0)
            XCTAssertEqual(run.glyphs.first?.utf16Index, 0)
            XCTAssertTrue(run.glyphs.allSatisfy { $0.id.rawValue != 0 && $0.utf16Index < "office München".utf16.count })
            XCTAssertFalse(try owner.outline(size: DrawingPoints(20), glyph: run.glyphs[0].id).isEmpty)
            let combining = try owner.shape("e\u{0301}")
            XCTAssertEqual(combining.glyphs.first?.utf16Index, 0)
            XCTAssertTrue(combining.glyphs.allSatisfy { $0.id.rawValue != 0 && $0.utf16Index < 2 })
            XCTAssertGreaterThan(combining.width, 0)
            XCTAssertThrowsError(try owner.shape(String(UnicodeScalar(0x10ffff)!))) { error in
                XCTAssertTrue(error is SharedTextShapingFailure)
            }
        }
    }

    func testPinnedSansAndTypewriterFacesShapeWithoutFallback() throws {
        for face in [OpenTypeTextFace.sansRegular, .sansBold, .sansItalic, .monoRegular] {
            let data = try OpenTypeMathResources.textData(face)
            let glyph = try FreeTypeOutlineFont(bytes: data, resource: face.resource()).glyph(for: 97).rawValue
            let owner = try TypographyTextFace(bytes: data, face: face, size: DrawingPoints(20))
            defer { try? owner.close() }
            let run = try owner.shape("abc")
            XCTAssertEqual(run.face, try face.resource())
            XCTAssertEqual(run.glyphs.first?.id.rawValue, glyph)
            XCTAssertGreaterThan(run.xHeight, 0)
            XCTAssertThrowsError(try owner.shape("\u{4E00}")) { XCTAssertTrue($0 is SharedTextShapingFailure) }
        }
    }

    func testModifiedFontIdentityIsRefused() throws {
        var data = try OpenTypeMathResources.stixTextData(.regular)
        data[data.startIndex] ^= 1
        XCTAssertThrowsError(try TypographyTextFace(bytes: data, face: .regular, size: DrawingPoints(20)))
    }
}
