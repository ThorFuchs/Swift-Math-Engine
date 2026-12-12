import Foundation
import XCTest
import SwiftMathModel
import SwiftMathOpenTypeResources
@testable import SwiftMathFontData

final class OpenTypeW26AccentRoleInventoryTests: XCTestCase {
    func testSelectedExact95ClosureAndPhysicalOnlyPairKeepActualAbsence() throws {
        let bytes = Array(try OpenTypeMathResources.mathData(.stixTwo))
        let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let data = try OpenTypeFontData(bytes:bytes,resource:identity.font,mathSHA256:identity.mathSHA256)
        let table = try OpenTypeSFNT(bytes:bytes).table("GSUB")
        let roles = try OpenTypeAccentRoleInventory(data:data,gsubTable:table,rolesData:OpenTypeMathResources.accentRolesData(.stixTwo))
        XCTAssertEqual(roles.physicalGlyphs.count,95)
        let source = try data.glyph(for:0x69)
        let target = try XCTUnwrap(roles.substitute(for:source,role:.aboveAccentDotlessBase))
        XCTAssertNotEqual(source,target)
        XCTAssertNotNil(try data.topAccentAttachment(of:source))
        XCTAssertNil(try data.topAccentAttachment(of:target))
        XCTAssertTrue(roles.physicalGlyphs.contains(source) && roles.physicalGlyphs.contains(target))
        let large = try data.construction(of:data.glyph(for:0x302),direction:.horizontal)
        let construction = try XCTUnwrap(large)
        for variant in construction.variants.dropFirst() {
            XCTAssertNil(roles.substitute(for:variant.glyph,role:.flattenedAboveAccentChosenMark))
        }
    }

    func testTamperedRoleAndGSUBBytesRefuseAndNextExactInventoryRemainsUsable() throws {
        let bytes = Array(try OpenTypeMathResources.mathData(.stixTwo)), identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let data = try OpenTypeFontData(bytes:bytes,resource:identity.font,mathSHA256:identity.mathSHA256)
        let table = try OpenTypeSFNT(bytes:bytes).table("GSUB"), selected = try OpenTypeMathResources.accentRolesData(.stixTwo)
        var changed = selected; changed[changed.startIndex] ^= 1
        XCTAssertThrowsError(try OpenTypeAccentRoleInventory(data:data,gsubTable:table,rolesData:changed))
        XCTAssertThrowsError(try OpenTypeAccentRoleInventory(data:data,gsubTable:table,rolesData:Data()))
        var badTable = table; badTable[badTable.count-1] ^= 1
        XCTAssertThrowsError(try OpenTypeAccentRoleInventory(data:data,gsubTable:badTable,rolesData:selected))
        XCTAssertEqual(try OpenTypeAccentRoleInventory(data:data,gsubTable:table,rolesData:selected).physicalGlyphs.count,95)
    }
}
