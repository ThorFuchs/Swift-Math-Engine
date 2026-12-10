import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
#if os(Linux)
import Crypto
#else
import CryptoKit
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

enum OperatorCoverage {
    static func request(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B09.owned.control", revision: 1), text: source, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline) throws -> ValidatedNotationDocument {
        let result = try TeXCompiler(registry: registry).compile(request(source, registry, mode))
        guard case .compiled(let doc) = result else {
            throw ContractError.invalid("Operator control rejected: " + source + "; " + String(describing: result))
        }
        return doc
    }
    static func xml(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> XMLDocument {
        guard case .exported(let core) = try CoreExporter(registry: registry).export(doc, target: .candidate2025) else {
            throw ContractError.invalid("Direct operator Core unsupported")
        }
        #expect(core.stylesheetRevision == CoreExporter.operatorDelimiterRevision)
        #expect(core.css.isEmpty && core.resourceDependencies.isEmpty)
        return try XMLDocument(xmlString: core.markup)
    }
}




