import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

enum FontStyleCoverage {
    static func request(_ text: String, _ registry: RegistrySnapshot, mode: MathMode = .display,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B08.control", revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, _ registry: RegistrySnapshot) throws -> ValidatedNotationDocument {
        guard case .compiled(let value) = try TeXCompiler(registry: registry).compile(request(text, registry)) else {
            throw ContractError.invalid("B08 control rejected: " + text)
        }
        return value
    }
    static func xml(_ notation: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> XMLDocument {
        guard case .exported(let bundle) = try CoreExporter(registry: registry).export(notation, target: .candidate2025) else {
            throw ContractError.invalid("B08 direct Core unavailable")
        }
        #expect(bundle.stylesheetRevision == CoreExporter.fontStyleRevision)
        #expect(bundle.resourceDependencies.isEmpty && bundle.css.isEmpty)
        return try XMLDocument(xmlString: bundle.markup)
    }
    static func values(_ xml: XMLDocument, _ xpath: String, attribute: String? = nil) throws -> [String] {
        try xml.nodes(forXPath: xpath).compactMap { node in
            attribute.map { (node as? XMLElement)?.sm02Attribute(forName: $0)?.stringValue } ?? node.stringValue
        }
    }
}








private extension CompileOutcome {
    var document: ValidatedNotationDocument? { if case .compiled(let value) = self { value } else { nil } }
    var errors: [Diagnostic] { if case .rejected(let values) = self { values } else { [] } }
}
