import Foundation
import Testing
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathOpenTypeResources


@Test func w19O3ResourceAndLogicalConstructionRoutingAreExplicit() throws {
    #expect(OpenTypeMathContract.semanticScalars.count == 69)
    #expect(OpenTypeMathContract.delimiterSemanticScalars.count == 14)
    #expect(try OpenTypeMathContract.delimiterConstructionScalar(for: 0x2223) == 0x007C)
    #expect(try OpenTypeMathContract.delimiterConstructionScalar(for: 0x2225) == 0x2016)
    #expect(throws: (any Error).self) { try OpenTypeMathContract.delimiterConstructionScalar(for: 0xE000) }
    let old = try OpenTypeMathResourceIdentity.stixO1(), new = try OpenTypeMathResourceIdentity.stixO3()
    #expect(old.font == new.font)
    #expect(old.semanticMap != new.semanticMap)
    #expect(old.manifestSHA256 != new.manifestSHA256)
    #expect(try JSONDecoder().decode(OpenTypeMathResourceIdentity.self, from: InspectionEncoding.encode(new)) == new)
    var bad = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(new)) as? [String: Any])
    bad["manifestSHA256"] = old.manifestSHA256.hex
    #expect(throws: (any Error).self) { try JSONDecoder().decode(OpenTypeMathResourceIdentity.self, from: JSONSerialization.data(withJSONObject: bad)) }
    #expect(try OpenTypeMathResources.stixO3Data() == OpenTypeMathResources.stixData())
    #expect(try !OpenTypeMathResources.o3SemanticMapData().isEmpty)
}
