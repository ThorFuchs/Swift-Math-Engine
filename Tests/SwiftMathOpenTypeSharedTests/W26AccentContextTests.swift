import Foundation
import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources

@Test func w26AccentContextSeparatesPhysicalAuthorityFromLogicalMeaning() throws {
    let old = try OpenTypeW26Contract.resources
    let new = try OpenTypeW26AccentContract.resources
    #expect(new != old)
    #expect(new.font == old.font)
    #expect(new.mathSHA256 == old.mathSHA256)
    #expect(new.semanticMap == old.semanticMap)
    #expect(new.font.features.isEmpty)
    #expect(try JSONDecoder().decode(OpenTypeMathResourceIdentity.self, from: InspectionEncoding.encode(new)) == new)
    #expect(throws: (any Error).self) {
        try OpenTypeMathResourceIdentity(revision: old.revision, font: new.font,
            mathSHA256: new.mathSHA256, manifestSHA256: new.manifestSHA256,
            decoderRevision: new.decoderRevision, devicePolicy: new.devicePolicy, semanticMap: new.semanticMap)
    }
    #expect(try OpenTypeMathContract.projectionProducer(for: .openTypeW25V3) != OpenTypeMathContract.projectionProducer(for: .openTypeW25V2))
}

@Test func w26AccentRoleBytesPreserveActualAbsenceAndOriginalConstruction() throws {
    let data = try OpenTypeMathResources.w26AccentRolesData()
    let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let glyphs = try #require(root["physicalClosure"] as? [[String: Any]])
    #expect(glyphs.count == 95)
    let original = try #require(glyphs.first { ($0["glyphID"] as? Int) == 263 })
    let dotless = try #require(glyphs.first { ($0["glyphID"] as? Int) == 368 })
    #expect(original["topAccentAttachment"] is [String: Any])
    #expect(dotless["topAccentAttachment"] is NSNull)
    let hat = try #require(glyphs.first { ($0["glyphID"] as? Int) == 732 })
    let flat = try #require(glyphs.first { ($0["glyphID"] as? Int) == 4800 })
    #expect(hat["horizontal"] is [String: Any])
    #expect(flat["horizontal"] is NSNull)
    #expect(try OpenTypeMathResources.stixW26AccentsData() == OpenTypeMathResources.stixW25Data())
}
