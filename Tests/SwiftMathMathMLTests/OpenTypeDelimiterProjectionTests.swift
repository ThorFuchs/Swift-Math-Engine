import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathMathML

private enum O3Source {
    static func request(_ source: String, id: String = "B18.O3", mode: MathMode = .inline,
                        registry: RegistrySnapshot, budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: id, revision: 1), text: source, profile: .katex019)),
                  registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ source: String, id: String = "B18.O3", mode: MathMode = .inline,
                        registry: RegistrySnapshot, budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let outcome = try TeXCompiler(registry: registry).compile(request(source, id: id, mode: mode, registry: registry, budgets: budgets))
        guard case .compiled(let doc) = outcome else {
            throw ContractError.invalid("Expected source " + source + ": " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
        }
        return doc
    }
    static func core(_ doc: ValidatedNotationDocument, registry: RegistrySnapshot) throws -> CoreExportOutcome {
        try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025)
    }
    static func requireCore(_ outcome: CoreExportOutcome) throws {
        guard case .exported = outcome else {
            throw ContractError.invalid("Expected independent logical Core: " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
        }
    }
    static func failure(_ body: () throws -> Void) throws -> OpenTypeProjectionFailure {
        do { try body() } catch let e as OpenTypeProjectionFailure { return e }
        throw ContractError.invalid("Expected real semantic boundary failure")
    }
    static func assertOriginal(_ p: OpenTypeSemanticProjection, doc: ValidatedNotationDocument) throws {
        #expect(p.document == doc && p.profile == .openTypeO3)
        #expect(p.producer == "W19.B.OpenType.delimiters.v1")
        #expect(p.semanticMap.digest.hex == "a08193e55eb5b1f89477278f459b0374d5ab1825e9ef139c3135444aa399921a")
        let normal = doc.draft.nodes.compactMap { n -> NodeID? in
            if case .atom = n.kind, n.delimiterIntent == nil { return n.id }; return nil
        }
        let endpoints = doc.draft.nodes.filter { $0.delimiterIntent != nil }
        #expect(p.atoms.map(\.nodeID) == normal)
        #expect(p.delimiters.map(\.nodeID) == endpoints.map(\.id))
        #expect(Set(normal).isDisjoint(with: Set(endpoints.map(\.id))))
        for (entry, node) in zip(p.delimiters, endpoints) {
            #expect(entry.intent == node.delimiterIntent)
            #expect(entry.logicalScalar == entry.intent.definition?.logicalText.unicodeScalars.first?.value)
            #expect(entry.intent.nullPolicy == .texNullSpace)
            #expect(entry.intent.atomClass == (entry.intent.side == .left ? .open : .close))
            try doc.draft.sources.validate(node.origin)
        }
    }
}





