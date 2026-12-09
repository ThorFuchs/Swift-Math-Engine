import XCTest
import SwiftMathModel
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources

final class OpenTypeTextPreparationTests: XCTestCase {
    func testPinnedTextPreparationMeasuresBlankAndRetainsOwner() throws {
        try OpenTypeFontProvider.withOwner(data: OpenTypeMathResources.stixW24Data(), identity: .stixW24(),
                                           profile: .openTypeW24) { owner in
            let text = try owner.prepareText()
            XCTAssertEqual(text.closure, owner.closure)
            XCTAssertEqual(text.ownerIdentity, owner.metrics.ownerIdentity)
            let blank = try text.glyph(for: 0xa0)
            XCTAssertGreaterThan(blank.advance.value, 0)
            XCTAssertEqual(blank.inkWidth.value, 0)
            XCTAssertEqual(blank.inkHeight.value, 0)
            for scalar in "speed meters".unicodeScalars where scalar.value != 0x20 {
                XCTAssertGreaterThan(try text.glyph(for: scalar.value).glyph.rawValue, 0)
            }
            XCTAssertThrowsError(try text.glyph(for: 0x1f600))
        }
    }
}
