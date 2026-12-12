import Foundation
import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources

@Test func w26DecorationPhysicalRolesKeepAtomAuthorityAndOriginalContextsFrozen() throws {
    #expect(OpenTypeW26DecorationContract.logicalScalars == OpenTypeW25Contract.logicalScalars)
    #expect(OpenTypeW26DecorationContract.decorationScalars.count == 15)
    #expect(OpenTypeW26DecorationContract.decorationScalars[.overbrace] == 0x23DE)
    #expect(!OpenTypeW26DecorationContract.logicalScalars.contains(0x23DE))
    let roleData = try OpenTypeMathResources.decorationRolesData(.stixTwo)
    let object = try #require(JSONSerialization.jsonObject(with: roleData) as? [String: Any])
    #expect((object["physicalGlyphs"] as? [[String: Any]])?.count == 61)
}
