import Darwin
import XCTest
import SwiftMathModel
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources

final class OpenTypeW26AccentPreparationTests: XCTestCase {
    func testRoleDataIsRequiredOnlyForExactV3AndNoOlderResourceCanBeMixed() throws {
        let bytes = try OpenTypeMathResources.stixW26AccentsData(), roles = try OpenTypeMathResources.w26AccentRolesData()
        XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixW26Accents(),profile:.openTypeW25V3))
        XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixW25(),profile:.openTypeW25V3,physicalRoleData:roles))
        XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixW25(),profile:.openTypeW25V2,physicalRoleData:roles))
        try OpenTypeFontProvider.withOwner(data:bytes,identity:.stixW26Accents(),profile:.openTypeW25V3,physicalRoleData:roles) { owner in
            var physical: UInt64 = 0; XCTAssertEqual(pthread_threadid_np(nil,&physical),0)
            XCTAssertEqual(physical,owner.creatingPhysicalThread)
            XCTAssertEqual(owner.providerRevision,OpenTypeW26AccentContract.providerProducer)
            XCTAssertEqual(owner.metrics.physicalAccentRoles?.physicalGlyphs.count,95)
            let source = try owner.metrics.glyph(for:0x69)
            let candidate = try owner.metrics.physicalSubstitution(for:source.glyph,role:.aboveAccentDotlessBase)
            let target = try XCTUnwrap(candidate)
            XCTAssertEqual(source.advance,target.advance)
            XCTAssertNotEqual(source.glyph,target.glyph)
            XCTAssertNotNil(try owner.metrics.data.topAccentAttachment(of:source.glyph))
            XCTAssertNil(try owner.metrics.data.topAccentAttachment(of:target.glyph))
            XCTAssertTrue(owner.metrics.preparedPhysicalGlyphs.contains(target.glyph))
            // Constructor/actual physical preparation, not a prepare-receipt timer.
        }
    }
}
