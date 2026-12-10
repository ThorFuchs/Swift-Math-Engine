// B-owned source/lowering tests; M's three exact target-contract paths are separate.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum PrimaryTables {
    static func request(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        _ budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B12.primary.control", revision: 1), text: source, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        _ budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let outcome = try TeXCompiler(registry: registry).compile(request(source, registry, mode, budgets))
        guard case .compiled(let doc) = outcome else { throw ContractError.invalid("Primary source rejected: \(source); \(outcome)") }
        return doc
    }
    static func table(_ doc: ValidatedNotationDocument) throws -> ([[NodeID]], TableIntent) {
        for node in doc.draft.nodes { if case .table(let rows, let intent) = node.kind { return (rows, intent) } }
        throw ContractError.invalid("No actual typed table")
    }
    static func export(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> CoreExportBundle {
        guard case .exported(let bundle) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025) else {
            throw ContractError.invalid("Primary Core failed")
        }
        return bundle
    }
    static func source(_ env: TableEnvironment, _ body: String, preamble: String = "lcr") -> String {
        #"\begin{"# + env.rawValue + "}" + (env.isArray ? "{" + preamble + "}" : "") + body + #"\end{"# + env.rawValue + "}"
    }
}





