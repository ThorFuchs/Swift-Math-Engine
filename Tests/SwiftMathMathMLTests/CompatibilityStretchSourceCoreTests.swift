// B17 owned source/Core controls. M owns its separately named target checker.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum StretchSource {
    static let decorations: [(DecorationKind, String?)] = [
        (.overrightarrow, "\u{2192}"), (.overleftarrow, "\u{2190}"), (.Overrightarrow, "\u{21d2}"),
        (.overleftrightarrow, "\u{2194}"), (.overgroup, "\u{23e0}"), (.overlinesegment, nil),
        (.overleftharpoon, "\u{21bc}"), (.overrightharpoon, "\u{21c0}"),
        (.underleftarrow, "\u{2190}"), (.underrightarrow, "\u{2192}"), (.underleftrightarrow, "\u{2194}"),
        (.undergroup, "\u{23e1}"), (.underlinesegment, nil), (.utilde, "~"),
        (.overbracket, "\u{23b4}"), (.underbracket, "\u{23b5}")
    ]
    static func request(_ text: String, _ registry: RegistrySnapshot, budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B17.K1", revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: .display, budgets: budgets)
    }
    static func compile(_ text: String, _ registry: RegistrySnapshot, budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request(text, registry, budgets: budgets)) else {
            throw ContractError.invalid("Expected actual stretch source compilation: " + text)
        }
        #expect(doc.draft.producer == .compatibilityCompiler(revision: "W18.B.TeX.features-stretch.v2"))
        #expect(doc.draft.registry == registry.identity && doc.schemaVersion == 8)
        for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
        return doc
    }
    static func core(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> CoreExportBundle {
        guard case .exported(let core) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025) else {
            throw ContractError.invalid("Expected stretch logical Core")
        }
        #expect(core.notation == doc && core.resourceDependencies.isEmpty && core.css.isEmpty)
        #expect(core.stylesheetRevision == "W18.B.Core.features-stretch.v2")
        let xml = try XMLDocument(xmlString: core.markup)
        #expect(try xml.nodes(forXPath: "//*[@data-node]").count == doc.draft.nodes.count)
        for node in doc.draft.nodes {
            #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1)
        }
        return core
    }
}



