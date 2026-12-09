import XCTest
import SwiftMathModel
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources

final class OpenTypeW26DecorationPreparationTests: XCTestCase {
    func testV4RequiresBothExactResourcesWithoutExpandingAtomAuthority() throws {
        let bytes = try OpenTypeMathResources.stixW26DecorationsData()
        let accents = try OpenTypeMathResources.w26AccentRolesData(), roles = try OpenTypeMathResources.w26DecorationRolesData()
        XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixW26Decorations(),profile:.openTypeW25V4,physicalRoleData:accents))
        XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixW26Decorations(),profile:.openTypeW25V4,decorationRoleData:roles))
        XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixW26Accents(),profile:.openTypeW25V3,physicalRoleData:accents,decorationRoleData:roles))
        try OpenTypeFontProvider.withOwner(data:bytes,identity:.stixW26Decorations(),profile:.openTypeW25V4,
            physicalRoleData:accents,decorationRoleData:roles) { owner in
            XCTAssertEqual(owner.metrics.physicalAccentRoles?.physicalGlyphs.count,95)
            XCTAssertEqual(owner.metrics.decorationRoles?.physicalGlyphs.count,61)
            let brace = try owner.metrics.decorationConstruction(for:.overbrace)
            XCTAssertTrue(owner.metrics.preparedPhysicalGlyphs.contains(brace.key.baseGlyph))
            XCTAssertThrowsError(try owner.metrics.glyph(for:0x23DE))
            XCTAssertEqual(owner.providerRevision,OpenTypeW26DecorationContract.providerProducer)
        }
    }
}
