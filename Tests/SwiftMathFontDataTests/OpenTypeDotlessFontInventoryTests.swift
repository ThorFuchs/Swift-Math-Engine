import Foundation
import XCTest
import SwiftMathModel
import SwiftMathOpenTypeResources
@testable import SwiftMathFontData

final class OpenTypeDotlessFontInventoryTests: XCTestCase {
    func testDotlessEnvelopeAddsExactlyTwoCmapMeaningsToTheStructuralScalars() throws {
        let resource = try OpenTypeDotlessContract.resources
        let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.mathData(.stixTwo)),
            resource:resource.font,mathSHA256:resource.mathSHA256)
        let successor = try OpenTypeStructuralFontInventory(data:data,profile:.openTypeSharedText)
        let added: Set<UInt32> = [0x1D6A4,0x1D6A5]
        XCTAssertEqual(Set(successor.scalars.map(\.logicalScalar)).subtracting(OpenTypeStructuralContract.logicalScalars),added)
        XCTAssertEqual(successor.scalars.count,OpenTypeStructuralContract.logicalScalars.count+2)
        XCTAssertEqual(successor.logicalMap,try OpenTypeDotlessContract.logicalMapIdentity)
        XCTAssertTrue(OpenTypeStructuralContract.logicalScalars.isDisjoint(with:added))
        for (scalar,expected,bmp) in [(UInt32(0x1D6A4),UInt16(3929),UInt32(0x131)),
                                      (UInt32(0x1D6A5),UInt16(3930),UInt32(0x237))] {
            let glyph = try data.glyph(for:scalar)
            XCTAssertEqual(glyph.rawValue,expected)
            XCTAssertNotEqual(glyph,try data.glyph(for:bmp))
            XCTAssertEqual(successor.scalars.first { $0.logicalScalar == scalar }?.glyph,glyph)
            XCTAssertTrue(successor.physicalGlyphs.contains(glyph))
            XCTAssertFalse(successor.missingScalars.contains(scalar))
        }
    }

    func testMathematicalDotlessCmapGlyphsStayDistinctFromExistingDtlsTargets() throws {
        let bytes = Array(try OpenTypeMathResources.mathData(.stixTwo))
        let resource = try OpenTypeDotlessContract.resources
        let data = try OpenTypeFontData(bytes:bytes,resource:resource.font,mathSHA256:resource.mathSHA256)
        let roles = try OpenTypeAccentRoleInventory(data:data,gsubTable:OpenTypeSFNT(bytes:bytes).table("GSUB"),
            rolesData:OpenTypeMathResources.accentRolesData(.stixTwo))
        XCTAssertEqual(roles.physicalGlyphs.count,95)
        for (dotted,dotless) in [(UInt32(0x1D456),UInt32(0x1D6A4)),(UInt32(0x1D457),UInt32(0x1D6A5))] {
            let original = try data.glyph(for:dotted), direct = try data.glyph(for:dotless)
            let substitution = try XCTUnwrap(roles.substitute(for:original,role:.aboveAccentDotlessBase))
            XCTAssertNotEqual(direct,original)
            XCTAssertNotEqual(direct,substitution)
            XCTAssertNil(roles.substitute(for:direct,role:.aboveAccentDotlessBase))
            XCTAssertNil(roles.substitute(for:direct,role:.flattenedAboveAccentChosenMark))
        }
    }
}
