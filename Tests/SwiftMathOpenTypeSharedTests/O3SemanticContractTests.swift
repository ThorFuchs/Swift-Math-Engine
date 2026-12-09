import Foundation
import Testing
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathOpenTypeResources

@Test func w19O3PartitionsAuthenticateOriginalEndpointsAndKeepOldMapClosed() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "E19.shared.fence", revision: 1),
        text: #"\left.\frac{x}{2}\right)"#, profile: .katex019)), registry: registry.identity, mode: .display)
    guard case .completed(.compiled(let doc)) = try MathEngine(compiler: TeXCompiler(registry: registry)).compile(request) else {
        Issue.record("Real existing source failed shared fence shape"); return
    }
    var atoms: [OpenTypeSemanticAtom] = [], delimiters: [OpenTypeSemanticDelimiter] = []
    for n in doc.draft.nodes {
        guard case .atom(let text, _, let cls, let variant) = n.kind else { continue }
        if let intent = n.delimiterIntent {
            delimiters.append(try .init(nodeID: n.id, logicalScalar: intent.definition?.logicalText.unicodeScalars.first?.value, intent: intent))
        } else {
            atoms.append(try .init(nodeID: n.id, scalars: [text == "x" ? 0x1D465 : 0x32], atomClass: cls, variant: variant))
        }
    }
    #expect(delimiters.count == 2)
    #expect(delimiters.filter { $0.logicalScalar == nil }.count == 1)
    func projection(_ values: [OpenTypeSemanticDelimiter], map: RegistryIdentity? = nil) throws -> OpenTypeSemanticProjection {
        try .init(document: doc, semanticMap: map ?? OpenTypeMathContract.delimiterSemanticMapIdentity,
            producer: OpenTypeMathContract.projectionProducer(for: .openTypeO3), atoms: atoms, profile: .openTypeO3, delimiters: values)
    }
    let good = try projection(delimiters)
    #expect(good.document == doc)
    #expect(try JSONDecoder().decode(OpenTypeSemanticProjection.self, from: InspectionEncoding.encode(good)) == good)
    #expect(throws: (any Error).self) { try projection(Array(delimiters.dropLast())) }
    #expect(throws: (any Error).self) { try projection(delimiters + delimiters) }
    #expect(throws: (any Error).self) { try projection(Array(delimiters.reversed())) }
    #expect(throws: (any Error).self) { try projection(delimiters, map: OpenTypeMathContract.semanticMapIdentity) }
    let invisible = try #require(delimiters.first { $0.logicalScalar == nil })
    var forged = delimiters
    forged[try #require(forged.firstIndex(of: invisible))] = try .init(nodeID: invisible.nodeID, logicalScalar: delimiters.last!.logicalScalar, intent: delimiters.last!.intent)
    #expect(throws: (any Error).self) { try projection(forged) }
    #expect(throws: (any Error).self) { try OpenTypeSemanticDelimiter(nodeID: invisible.nodeID, logicalScalar: 0xE000, intent: invisible.intent) }
    #expect(throws: (any Error).self) { try OpenTypeSemanticAtom(nodeID: invisible.nodeID, scalars: [40], atomClass: .open, variant: .normal) }
}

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
