import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML
import SwiftMathFixtureKit

@Test func w26PublicationRequiresActualNewProducerCSSAndCurrentPolicyWhileOldWireConserves() throws {
    let registry = try RegistrySnapshot.w24EverydaySource()
    let request = try CompileRequest(sources: .init(primary: .init(
        key: .init(documentID: "E26.publication", revision: 1),
        text: #"\begin{array}{c|c}\hline a&b\\c&d\end{array}"#,
        profile: W24Contract.sourceProfile)), registry: registry.identity, mode: .display)
    let key = try W23ReferenceRequestIdentity(referenceContext: .current(), request: request,
        token: .init(id: "E26.current-publication", generation: 1), instanceID: "E26.window",
        fixtureID: "E26.publication", sourceEpoch: 1, nativeProfile: .openTypeW24,
        fontSizeCSSPixels: 20, dark: false)
    guard case .compiled(let document) = try TeXCompiler(registry: registry).compile(request) else {
        throw ContractError.invalid("Required real W26 publication source rejected")
    }
    let result = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle,
        presentationPolicy: .structuralW26).export(document, target: .presentationW23)
    guard case .exported(let bundle) = result else {
        throw ContractError.invalid("Required actual single-rule W26 export unavailable")
    }
    let publication = try W23PresentationPublication(identity: key, compilation: document,
        target: .presentationW23, outcome: result, policy: .structuralW26)
    try publication.validateCurrent(key, policy: .structuralW26)
    #expect(bundle.stylesheetRevision == W23PresentationPublication.structuralW26PolicyRevision)
    #expect(NativeEvidenceDigest.bytes(Data(bundle.css.utf8)) == W23PresentationPublication.structuralW26CSSDigest)
    for oldPolicy in [PresentationPublicationPolicy.released, .structuralW25] {
        #expect(throws: (any Error).self) { try publication.validateCurrent(key, policy: oldPolicy) }
        #expect(throws: (any Error).self) {
            try W23PresentationPublication(identity: key, compilation: document,
                target: .presentationW23, outcome: result, policy: oldPolicy)
        }
    }
    let bytes = try InspectionEncoding.encode(publication)
    #expect(try JSONDecoder().decode(W23PresentationPublication.self, from: bytes) == publication)
    for retag in ["released", "structuralW25", nil] {
        var object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        if let retag { object["policy"] = retag } else { object.removeValue(forKey: "policy") }
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(W23PresentationPublication.self, from: JSONSerialization.data(withJSONObject: object))
        }
    }
    let tampered = CoreExportOutcome.exported(.init(notation: bundle.notation,
        coreSnapshot: bundle.coreSnapshot, markup: bundle.markup, css: bundle.css + " ",
        stylesheetRevision: bundle.stylesheetRevision, resourceDependencies: [], diagnostics: bundle.diagnostics))
    var object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    object["outcome"] = try JSONSerialization.jsonObject(with: InspectionEncoding.encode(tampered))
    object["outcomeSHA256"] = try JSONSerialization.jsonObject(with: InspectionEncoding.encode(
        SHA256Digest(NativeEvidenceDigest.value(tampered))), options: .fragmentsAllowed)
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(W23PresentationPublication.self, from: JSONSerialization.data(withJSONObject: object))
    }
}
