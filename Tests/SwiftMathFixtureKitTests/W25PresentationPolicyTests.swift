import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML
import SwiftMathFixtureKit

@Test func w25PublicationRequiresExplicitPolicyAndExactProducerCSSWithoutChangingReleasedWire() throws {
    let registry = try RegistrySnapshot.w24EverydaySource()
    let request = try CompileRequest(sources: .init(primary: .init(
        key: .init(documentID: "E25.policy", revision: 1),
        text: #"\big(x\big)+\bigm|"#, profile: W24Contract.sourceProfile)),
        registry: registry.identity, mode: .display)
    let key = try W23ReferenceRequestIdentity(referenceContext: .current(), request: request,
        token: .init(id: "E25.actual-policy", generation: 1), instanceID: "E25.window",
        fixtureID: "E25.policy", sourceEpoch: 1, nativeProfile: .openTypeW25V5,
        fontSizeCSSPixels: 20, dark: false)
    guard case .compiled(let document) = try TeXCompiler(registry: registry).compile(request) else {
        throw ContractError.invalid("Required public structural source did not compile")
    }
    let old = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
        .export(document, target: .presentationW23)
    let selected = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle,
        presentationPolicy: .structuralW25).export(document, target: .presentationW23)
    guard case .exported = old, case .exported = selected else {
        throw ContractError.invalid("Required real old/new Presentation exports unavailable")
    }
    let released = try W23PresentationPublication(identity: key, compilation: document,
        target: .presentationW23, outcome: old)
    let current = try W23PresentationPublication(identity: key, compilation: document,
        target: .presentationW23, outcome: selected, policy: .structuralW25)
    try released.validateCurrent(key)
    try current.validateCurrent(key, policy: .structuralW25)
    #expect(throws: (any Error).self) { try current.validateCurrent(key) }
    #expect(throws: (any Error).self) { try released.validateCurrent(key, policy: .structuralW25) }
    #expect(throws: (any Error).self) {
        try W23PresentationPublication(identity: key, compilation: document,
            target: .presentationW23, outcome: selected)
    }
    #expect(throws: (any Error).self) {
        try W23PresentationPublication(identity: key, compilation: document,
            target: .presentationW23, outcome: old, policy: .structuralW25)
    }
    let oldBytes = try InspectionEncoding.encode(released)
    let oldObject = try #require(JSONSerialization.jsonObject(with: oldBytes) as? [String: Any])
    #expect(oldObject["policy"] == nil)
    #expect(try InspectionEncoding.encode(JSONDecoder().decode(W23PresentationPublication.self,
        from: oldBytes)) == oldBytes)
    let bytes = try InspectionEncoding.encode(current)
    #expect(try JSONDecoder().decode(W23PresentationPublication.self, from: bytes) == current)
    var object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    object.removeValue(forKey: "policy")
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(W23PresentationPublication.self,
            from: JSONSerialization.data(withJSONObject: object))
    }
}
