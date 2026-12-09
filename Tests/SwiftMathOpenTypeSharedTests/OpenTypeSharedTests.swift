import Foundation
import Testing
#if os(Linux)
import Crypto
#else
import CryptoKit
#endif
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathOpenTypeResources

@Test func finiteOpenTypeResourceAndOldResolutionEncodingsStaySeparate() throws {
    let identity = try OpenTypeMathResourceIdentity.stixO1()
    let font = try OpenTypeMathContract.stixFont()
    let closure = try FontClosure(resolution: .openTypeMath(identity), fonts: [font])
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    #expect(try decoder.decode(FontClosure.self, from: encoder.encode(closure)) == closure)
    var object = try #require(JSONSerialization.jsonObject(with: encoder.encode(identity)) as? [String: Any])
    object["mathSHA256"] = String(repeating: "1", count: 64)
    #expect(throws: (any Error).self) { try decoder.decode(OpenTypeMathResourceIdentity.self, from: JSONSerialization.data(withJSONObject: object)) }
    let other = try FontResource(id: FontID(rawValue: "foreign"), binarySHA256: SHA256Digest(String(repeating: "2", count: 64)),
        faceIndex: 0, postScriptName: "Foreign", glyphCount: 2, unitsPerEm: 1000)
    #expect(throws: (any Error).self) { try FontClosure(resolution: .openTypeMath(identity), fonts: [font, other]) }
    #expect(throws: (any Error).self) { try FontClosure(resolution: .openTypeMath(identity), fonts: [other]) }
    let old: ResourceResolution = try .katexCompatibility(commit: EngineContract.katexCommit, inventorySHA256: SHA256Digest(String(repeating: "3", count: 64)))
    let oldObject = try #require(JSONSerialization.jsonObject(with: encoder.encode(old)) as? [String: Any])
    #expect(Set(oldObject.keys) == ["katexCompatibility"])
    #expect(LayoutProfile.openTypeV1.rawValue == "OpenTypeMath.v1")
    #expect(LayoutProfile.openTypeO1 != .openTypeV1)
    let bytes = try OpenTypeMathResources.stixData()
    #expect(bytes.count == 838_652)
    #expect(SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() == OpenTypeMathContract.fontSHA256)
}

@Test func designUnitsAndPercentagesScaleOnceFromNominal() throws {
    let nominal = try DrawingPoints(20)
    #expect(try MathPercentage(70).applying(toNominal: nominal).value == 14)
    #expect(try MathPercentage(55).applying(toNominal: nominal).value == 11)
    #expect(try OpenTypeMathContract.points(FontDesignUnits(-58), pointSize: nominal, unitsPerEm: 1000).value == -1.16)
    #expect(throws: (any Error).self) { try MathPercentage(101) }
    #expect(throws: (any Error).self) { try MathPercentage(0).applying(toNominal: nominal) }
    #expect(throws: (any Error).self) { try OpenTypeMathContract.points(FontDesignUnits(1), pointSize: nominal, unitsPerEm: 0) }
    #expect(throws: (any Error).self) { try OpenTypeMathContract.points(FontDesignUnits(Double.greatestFiniteMagnitude), pointSize: DrawingPoints(40), unitsPerEm: 1000) }
}

@Test func projectionRetainsRealCompiledDocumentAndRejectsIncompleteForeignOrPhysicalPayload() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    let req = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "shared-o1-real-source", revision: 1), text: "x^2", profile: .katex019)), registry: registry.identity, mode: .inline)
    guard case .completed(.compiled(let doc)) = try MathEngine(compiler: TeXCompiler(registry: registry)).compile(req) else {
        Issue.record("Real source compiler rejected x^2"); return
    }
    let atoms = try doc.draft.nodes.compactMap { n -> OpenTypeSemanticAtom? in
        guard case .atom(let text, _, let cls, let variant) = n.kind else { return nil }
        let scalar: UInt32 = text == "x" ? 0x1D465 : 0x32
        return try OpenTypeSemanticAtom(nodeID: n.id, scalars: [scalar], atomClass: cls, variant: variant)
    }
    func projection(_ values: [OpenTypeSemanticAtom], map: RegistryIdentity? = nil) throws -> OpenTypeSemanticProjection {
        try .init(document: doc, semanticMap: map ?? OpenTypeMathContract.semanticMapIdentity,
                  producer: OpenTypeMathContract.projectionProducer, atoms: values)
    }
    let result = try projection(atoms)
    #expect(result.document == doc)
    #expect(try JSONDecoder().decode(OpenTypeSemanticProjection.self, from: JSONEncoder().encode(result)) == result)
    #expect(throws: (any Error).self) { try projection(Array(atoms.dropLast())) }
    #expect(throws: (any Error).self) { try projection(atoms + [atoms[0]]) }
    #expect(throws: (any Error).self) { try projection(atoms, map: .init(revision: "foreign", digest: SHA256Digest(String(repeating: "4", count: 64)))) }
    #expect(throws: (any Error).self) { try OpenTypeSemanticAtom(nodeID: atoms[0].nodeID, scalars: [0xE131], atomClass: .ordinary, variant: .italic) }
    #expect(throws: (any Error).self) { try OpenTypeSemanticAtom(nodeID: atoms[0].nodeID, scalars: [], atomClass: .ordinary, variant: .italic) }
    var excessive = atoms
    excessive[0] = try .init(nodeID: atoms[0].nodeID, scalars: Array(repeating: 0x1D465, count: doc.budgets.tokens), atomClass: atoms[0].atomClass, variant: atoms[0].variant)
    #expect(throws: (any Error).self) { try projection(excessive) }
}
