import Foundation
import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources

@Test func w26DecorationPhysicalRolesKeepAtomAuthorityAndOriginalContextsFrozen() throws {
    #expect(OpenTypeDecorationContract.logicalScalars == OpenTypeStructuralContract.logicalScalars)
    #expect(OpenTypeDecorationContract.decorationScalars.count == 15)
    #expect(OpenTypeDecorationContract.decorationScalars[.overbrace] == 0x23DE)
    #expect(!OpenTypeDecorationContract.logicalScalars.contains(0x23DE))
    let roleData = try OpenTypeMathResources.decorationRolesData(.stixTwo)
    let object = try #require(JSONSerialization.jsonObject(with: roleData) as? [String: Any])
    #expect((object["physicalGlyphs"] as? [[String: Any]])?.count == 61)
}
