import Foundation
import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources

@Test func w26AccentRoleBytesPreserveActualAbsenceAndOriginalConstruction() throws {
    let data = try OpenTypeMathResources.accentRolesData(.stixTwo)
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
}
