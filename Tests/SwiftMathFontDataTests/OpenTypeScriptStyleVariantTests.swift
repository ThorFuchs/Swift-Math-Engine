import Foundation
import XCTest
import SwiftMathModel
import SwiftMathOpenTypeResources
@testable import SwiftMathFontData

final class OpenTypeScriptStyleVariantTests: XCTestCase {
    private func alternates(_ face: OpenTypeMathFace) throws -> (prime: SwiftMathModel.GlyphID, alternates: [SwiftMathModel.GlyphID]?) {
        let bytes = Array(try OpenTypeMathResources.mathData(face))
        let identity = try OpenTypeMathResourceIdentity.packaged(face)
        let data = try OpenTypeFontData(bytes: bytes, resource: identity.font, mathSHA256: identity.mathSHA256)
        let prime = try data.glyph(for: 0x2032)
        let table = try OpenTypeSFNT(bytes: bytes).table("GSUB")
        let result = try OpenTypeScriptStyleVariants.alternates(of: [prime], gsub: table, glyphCount: Int(data.resource.glyphCount))
        return (prime, result[prime])
    }

    /// The prime of an OpenType math font is drawn raised and small; in a
    /// superscript the font's `ssty` alternates draw it (STIX Two: minute.ssty
    /// and minute.ssty2, IBM Plex Math: uni2032.ssty1 for both styles).
    func testPrimesHaveTheirFontsScriptStyleAlternates() throws {
        let stix = try alternates(.stixTwo)
        XCTAssertEqual(stix.prime.rawValue, 1209)
        XCTAssertEqual(stix.alternates?.map(\.rawValue), [4515, 4764])
        let plex = try alternates(.ibmPlex)
        XCTAssertEqual(plex.prime.rawValue, 4497)
        XCTAssertEqual(plex.alternates?.map(\.rawValue), [4504, 4504])
    }

    func testAGlyphWithoutAlternatesAndAnEmptyTableHaveNone() throws {
        let bytes = Array(try OpenTypeMathResources.mathData(.stixTwo))
        let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let data = try OpenTypeFontData(bytes: bytes, resource: identity.font, mathSHA256: identity.mathSHA256)
        let table = try OpenTypeSFNT(bytes: bytes).table("GSUB")
        let star = try data.glyph(for: 0x2A) // `*`: STIX Two has no `ssty` alternate for it
        let count = Int(data.resource.glyphCount)
        XCTAssertEqual(try OpenTypeScriptStyleVariants.alternates(of: [star], gsub: table, glyphCount: count)[star], nil)
        XCTAssertTrue(try OpenTypeScriptStyleVariants.alternates(of: [star], gsub: [], glyphCount: count).isEmpty)
        XCTAssertThrowsError(try OpenTypeScriptStyleVariants.alternates(of: [star], gsub: Array(table.prefix(6)), glyphCount: count))
    }
}
