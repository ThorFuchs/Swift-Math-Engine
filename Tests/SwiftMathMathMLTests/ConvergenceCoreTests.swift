import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathContractFixtures
@testable import SwiftMathMathML

private enum K19 {
    static var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
    static func request(_ text: String, _ registry: RegistrySnapshot, mode: MathMode = .display,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B18.K19", revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, _ registry: RegistrySnapshot, mode: MathMode = .display,
                        budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let outcome = try TeXCompiler(registry: registry).compile(request(text, registry, mode: mode, budgets: budgets))
        guard case .compiled(let doc) = outcome else { throw ContractError.invalid("K19 source " + text + ": " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self)) }
        return doc
    }
    static func core(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot,
                     target: CoreTarget = .convergenceW19) throws -> CoreExportOutcome {
        try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: target)
    }
    static func exported(_ outcome: CoreExportOutcome) throws -> CoreExportBundle {
        guard case .exported(let bundle) = outcome else { throw ContractError.invalid("K19 expected Core: " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self)) }
        return bundle
    }
    static func ruleTokens(_ bundle: CoreExportBundle) throws -> [String] {
        try XMLDocument(xmlString: bundle.markup).nodes(forXPath: "//*[local-name()='mfrac']/@linethickness").compactMap(\.stringValue)
    }
    static func original(_ bundle: CoreExportBundle, _ doc: ValidatedNotationDocument) throws {
        #expect(bundle.notation == doc && bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
        #expect(bundle.coreSnapshot == .convergenceW19 && bundle.stylesheetRevision == "W19.B.Core.convergence.v1")
        let xml = try XMLDocument(xmlString: bundle.markup)
        for node in doc.draft.nodes {
            #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1)
        }
        #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue?.utf8.elementsEqual(doc.draft.sources.primary.text.utf8) == true)
    }
}

@Test func k19Independent240RationalVectorsAndFiniteHalfEvenBoundaries() throws {
    struct Rational: Decodable { let numerator: UInt64; let denominator: UInt64 }
    struct Vector: Decodable { let value: Rational; let unit: FeatureLengthUnit; let style: MathStyle; let token: String }
    struct Vectors: Decodable { let cases: [Vector] }
    let vectors = try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: K19.root.appendingPathComponent("Evidence/Admission/E19/Owners/M/Policy/UNIT_POLICY_VECTORS.json")))
    #expect(vectors.cases.count == 240)
    for row in vectors.cases {
        let value = Double(row.value.numerator) / Double(row.value.denominator)
        let actual = try CoreConvergenceLength.serialize(.init(value: value, unit: row.unit), style: row.style)
        #expect(actual.token == row.token)
        #expect(actual.token.utf8.count <= 30 && !actual.token.contains("e+") && !actual.token.contains("e-"))
    }
    // These terminating nineteen-place rationals also need a fidelity note.
    let down = try CoreConvergenceLength.serialize(.init(value: 0.000016, unit: .sp), style: .text)
    let up = try CoreConvergenceLength.serialize(.init(value: 0.000048, unit: .sp), style: .text)
    #expect(down.token == "0.000000000024414062em" && down.rounded)
    #expect(up.token == "0.000000000073242188em" && up.rounded)
    #expect(try CoreConvergenceLength.serialize(.init(value: 1, unit: .pt), style: .text) == .init(token: "0.1em", rounded: false))
    for value in [Double.nan, .infinity, -.infinity, 0, -1, 1_000_001, 0.0000001, 0.1234567] {
        #expect(throws: CoreConvergenceLength.Failure.self) { _ = try CoreConvergenceLength.serialize(.init(value: value, unit: .pt), style: .text) }
    }
    #expect(throws: CoreConvergenceLength.Failure.self) { _ = try CoreConvergenceLength.decimal(numerator: 1, denominator: UInt64.max) }
    #expect(throws: CoreConvergenceLength.Failure.self) { _ = try CoreConvergenceLength.decimal(numerator: 1_000_000_000, denominator: 1) }
}



