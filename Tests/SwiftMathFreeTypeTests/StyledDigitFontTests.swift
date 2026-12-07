import XCTest
@testable import SwiftMathFreeType
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathFontData

final class StyledDigitFontTests: XCTestCase {
    func testPinnedFacesExposeExpectedDigitsAndRejectMissingGlyph() throws {
        let owner = try FreeTypeKaTeXOwner(registry: RegistrySnapshot.w24EverydaySource())
        defer { try? owner.close() }
        for (face, first) in [(KaTeXFace.mainItalic, 18), (.sansSerifItalic, 19), (.fraktur, 16)] {
            let font = try owner.face(for: face.fontID)
            for digit in 0...9 {
                let glyph = try font.glyph(for: UInt32(48 + digit))
                XCTAssertEqual(Int(glyph.rawValue), first + digit, "\(face) / \(digit)")
                XCTAssertEqual(owner.metrics.glyph(UInt32(48 + digit), face: face)?.glyph, glyph)
            }
            XCTAssertThrowsError(try font.glyph(for: 0x10ffff))
        }
    }
}
