import Foundation
import Testing
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

// Shared DTO/source-selection controls, not a native backend or an O2 projector.
private func w18Shape() throws -> (ValidatedNotationDocument, [OpenTypeSemanticAtom]) {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "E18.shared.shape", revision: 1),
        text: "x^2", profile: .katex019)), registry: registry.identity, mode: .inline)
    guard case .completed(.compiled(let doc)) = try MathEngine(compiler: TeXCompiler(registry: registry)).compile(request) else {
        throw ContractError.invalid("Existing real source rejected shared shape control")
    }
    return (doc, try doc.draft.nodes.compactMap { n in
        guard case .atom(let text, _, let cls, let variant) = n.kind else { return nil }
        return try OpenTypeSemanticAtom(nodeID: n.id, scalars: [text == "x" ? 0x1D465 : 0x32], atomClass: cls, variant: variant)
    })
}

@Test func w18ProjectionDiscriminatorPreservesOldWireAndOriginalDocument() throws {
    let (doc, atoms) = try w18Shape(), map = try OpenTypeMathContract.semanticMapIdentity
    let old = try OpenTypeSemanticProjection(document: doc, semanticMap: map,
        producer: OpenTypeMathContract.projectionProducer, atoms: atoms)
    let oldBytes = try InspectionEncoding.encode(old)
    let oldObject = try #require(JSONSerialization.jsonObject(with: oldBytes) as? [String: Any])
    #expect(Set(oldObject.keys) == ["document", "semanticMap", "producer", "atoms"])
    #expect(try JSONDecoder().decode(OpenTypeSemanticProjection.self, from: oldBytes) == old)
    for profile in [LayoutProfile.openTypeO1V2, .openTypeO2] {
        let value = try OpenTypeSemanticProjection(document: doc, semanticMap: map,
            producer: OpenTypeMathContract.projectionProducer(for: profile), atoms: atoms, profile: profile)
        #expect(value.document == doc)
        let object = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(value)) as? [String: Any])
        #expect(object["profile"] as? String == profile.rawValue)
        #expect(try JSONDecoder().decode(OpenTypeSemanticProjection.self, from: InspectionEncoding.encode(value)) == value)
    }
}

@Test func w18ProjectionRejectsProfileProducerOrderAndLegacyForgery() throws {
    let (doc, atoms) = try w18Shape(), map = try OpenTypeMathContract.semanticMapIdentity
    #expect(throws: (any Error).self) {
        try OpenTypeSemanticProjection(document: doc, semanticMap: map,
            producer: OpenTypeMathContract.projectionProducer, atoms: atoms, profile: .openTypeO2)
    }
    #expect(throws: (any Error).self) {
        try OpenTypeSemanticProjection(document: doc, semanticMap: map,
            producer: OpenTypeMathContract.fractionProjectionProducer, atoms: atoms)
    }
    #expect(throws: (any Error).self) {
        try OpenTypeSemanticProjection(document: doc, semanticMap: map,
            producer: OpenTypeMathContract.fractionProjectionProducer, atoms: Array(atoms.reversed()), profile: .openTypeO2)
    }
    #expect(throws: (any Error).self) {
        try OpenTypeSemanticProjection(document: doc, semanticMap: map,
            producer: OpenTypeMathContract.projectionProducer, atoms: atoms, profile: .openTypeV1)
    }
    let new = try OpenTypeSemanticProjection(document: doc, semanticMap: map,
        producer: OpenTypeMathContract.fractionProjectionProducer, atoms: atoms, profile: .openTypeO2)
    var object = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(new)) as? [String: Any])
    object.removeValue(forKey: "profile")
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(OpenTypeSemanticProjection.self, from: JSONSerialization.data(withJSONObject: object))
    }
}

@Test func w18FinitePoliciesDoNotActivateGenericOpenTypeOrChangeResources() throws {
    #expect(try OpenTypeMathContract.layoutPolicy(for: .openTypeO1) == "W17.C.opentype-scripts.v1")
    #expect(try OpenTypeMathContract.metricsRevision(for: .openTypeO1) == "W17.C.opentype-metrics.v1")
    #expect(try OpenTypeMathContract.layoutPolicy(for: .openTypeO1V2) != OpenTypeMathContract.layoutPolicy(for: .openTypeO2))
    #expect(try OpenTypeMathContract.metricsRevision(for: .openTypeO1V2) == OpenTypeMathContract.metricsRevision(for: .openTypeO2))
    #expect(throws: (any Error).self) { try OpenTypeMathContract.layoutPolicy(for: .openTypeV1) }
    #expect(throws: (any Error).self) { try OpenTypeMathContract.projectionProducer(for: .katex019) }
    #expect(try OpenTypeMathResourceIdentity.stixO1().semanticMap == OpenTypeMathContract.semanticMapIdentity)
    #expect(OpenTypeMathContract.semanticScalars.count == 69)
}

@Test func w18StretchSelectionConservesDotlessAndAllOldSelections() throws {
    let next = try RegistrySnapshot.featuresStretchDotless()
    #expect(next.identity.revision == "E18.features-stretch-dotless.v1")
    #expect(try next.featureSelection().tier == .stretch)
    #expect(try RegistrySnapshot.featuresPrimaryDotless().identity.digest.hex == "cebd4fe1d6a8631ac0daa31597683a6358f765cf4f0a4e0d98d24bb7ef0e19f2")
    #expect(try RegistrySnapshot.featuresStretch().identity.digest.hex == "36b3a57e2f8cd4770533e283622bb718a88206dc486d586ffcbdbea07f1a8200")
    // Same reviewed aliases and semantic/physical split; no expected-output edits.
    let old = try RegistrySnapshot.featuresPrimaryDotless()
    for spelling in ["\\imath", "\\jmath"] {
        #expect(next.manifest.symbols.first { $0.input == spelling } == old.manifest.symbols.first { $0.input == spelling })
    }
}
