import Foundation
import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources

@Test func w26DecorationPhysicalRolesKeepAtomAuthorityAndOriginalContextsFrozen() throws {
    let resources = try OpenTypeW26DecorationContract.resources
    #expect(try resources != OpenTypeW26AccentContract.resources)
    #expect(try resources.semanticMap == OpenTypeW25Contract.logicalMapIdentity)
    #expect(resources.font.features.isEmpty)
    #expect(OpenTypeW26DecorationContract.logicalScalars == OpenTypeW25Contract.logicalScalars)
    #expect(OpenTypeW26DecorationContract.decorationScalars.count == 15)
    #expect(OpenTypeW26DecorationContract.decorationScalars[.overbrace] == 0x23DE)
    #expect(!OpenTypeW26DecorationContract.logicalScalars.contains(0x23DE))
    #expect(throws: (any Error).self) {
        try OpenTypeMathResourceIdentity(revision: resources.revision, font: resources.font,
            mathSHA256: resources.mathSHA256, manifestSHA256: OpenTypeW26AccentContract.resources.manifestSHA256,
            decoderRevision: resources.decoderRevision, devicePolicy: resources.devicePolicy, semanticMap: resources.semanticMap)
    }
    let roleData = try OpenTypeMathResources.w26DecorationRolesData()
    let object = try #require(JSONSerialization.jsonObject(with: roleData) as? [String: Any])
    #expect((object["physicalGlyphs"] as? [[String: Any]])?.count == 61)
    #expect(try OpenTypeMathResources.stixW26DecorationsData() == OpenTypeMathResources.stixW25Data())
}
