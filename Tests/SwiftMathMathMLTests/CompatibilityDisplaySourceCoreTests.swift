import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathMathML

private enum DisplaySource {
    static func source(_ environment: TableEnvironment, body: String, pair: String = "{2}") -> String {
        #"\begin{"# + environment.rawValue + "}" + (environment == .alignatStar ? pair : "") + body
            + #"\end{"# + environment.rawValue + "}"
    }
    static func request(_ text: String, _ registry: RegistrySnapshot, mode: MathMode = .display,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B17.display", revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, _ registry: RegistrySnapshot) throws -> ValidatedNotationDocument {
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request(text, registry)) else {
            throw ContractError.invalid("Expected actual selected display source: " + text)
        }
        #expect(doc.draft.producer == .compatibilityCompiler(revision: "W18.B.TeX.features-display.v2"))
        return doc
    }
    static func core(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> CoreExportBundle {
        let outcome = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025)
        guard case .exported(let bundle) = outcome else {
            let actual = String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self)
            throw ContractError.invalid("Expected logical display Core; source=" + doc.draft.sources.primary.text + "; actualCore=" + actual)
        }
        #expect(bundle.stylesheetRevision == "W18.B.Core.features-display.v2" && bundle.notation == doc)
        #expect(bundle.resourceDependencies.isEmpty && bundle.css.isEmpty)
        let xml = try XMLDocument(xmlString: bundle.markup)
        for node in doc.draft.nodes { #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1) }
        #expect(bundle.diagnostics.contains { $0.featureID == "core-display-environments" && $0.code == .fidelityLoss })
        return bundle
    }
    static func reject(_ text: String, _ registry: RegistrySnapshot, code: Diagnostic.Code,
                       mode: MathMode = .display, budgets: EngineBudgets = .init()) throws {
        guard case .rejected(let diagnostics) = try TeXCompiler(registry: registry).compile(request(text, registry, mode: mode, budgets: budgets)) else {
            Issue.record("Expected distinct display source rejection"); return
        }
        #expect(diagnostics.first?.code == code && diagnostics.allSatisfy { $0.backend == .source })
    }
}




