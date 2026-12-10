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

private enum KFraction {
    static func request(_ source: String, _ registry: RegistrySnapshot, mode: MathMode = .display, budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B17.fraction-source", revision: 1), text: source, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ source: String, _ registry: RegistrySnapshot, mode: MathMode = .display) throws -> ValidatedNotationDocument {
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request(source, registry, mode: mode)) else {
            throw ContractError.invalid("Expected actual selected fraction source: " + source)
        }
        let producer = registry.identity == (try RegistrySnapshot.featuresDisplayDotlessV2Identity)
            ? "W18.B.TeX.features-display.v2" : "W18.B.TeX.features-stretch.v2"
        #expect(doc.draft.producer == .compatibilityCompiler(revision: producer))
        return doc
    }
    static func owner(_ doc: ValidatedNotationDocument, _ command: FeatureFractionCommand) throws -> NotationNode {
        try #require(doc.draft.nodes.first { $0.generalizedFractionIntent?.command == command })
    }
    static func core(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> CoreExportBundle {
        guard case .exported(let bundle) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025) else {
            throw ContractError.invalid("Expected finite generalized fraction Core")
        }
        #expect(bundle.notation == doc && bundle.resourceDependencies.isEmpty && bundle.css.isEmpty)
        #expect(bundle.stylesheetRevision == (registry.identity == (try RegistrySnapshot.featuresDisplayDotlessV2Identity)
            ? "W18.B.Core.features-display.v2" : "W18.B.Core.features-stretch.v2"))
        let xml = try XMLDocument(xmlString: bundle.markup)
        for node in doc.draft.nodes { #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1) }
        return bundle
    }
    static func atoms(_ id: NodeID, _ doc: ValidatedNotationDocument) -> String {
        let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        var stack = [id], text = ""
        while let id = stack.popLast(), let node = nodes[id] {
            if case .atom(let value, _, _, _) = node.kind { text += node.coreText ?? value }
            else { stack += node.kind.children.reversed() }
        }
        return text
    }
    static func forged(_ doc: ValidatedNotationDocument, node: NotationNode,
                       intent: GeneralizedFractionIntent, registry: RegistryIdentity? = nil) throws -> ValidatedNotationDocument {
        let replacement = NotationNode(id: node.id, kind: node.kind, origin: node.origin, generalizedFractionIntent: intent)
        return try .init(.init(sources: doc.draft.sources, registry: registry ?? doc.draft.registry, mode: doc.draft.mode,
            producer: .manualContractFixture(id: "B17.provenance-forgery"), root: doc.draft.root,
            nodes: doc.draft.nodes.map { $0.id == node.id ? replacement : $0 }, atomContractRevision: FeatureContract.revision), budgets: doc.budgets)
    }
}






// Independent A106 source-role vectors from a32cb8e022279de1054b7213f0aaf88583010685,
// Specs/A17/K101/genfrac-role-expectations.json. No glyph/argument-side inference.
private let a17GenfracRoles: [(input: String, side: String, id: String?, logical: String?)] = [
    ("(", "left", "(", "("),
    ("(", "right", nil, nil),
    ("\\lparen", "left", "\\lparen", "("),
    ("\\lparen", "right", nil, nil),
    (")", "left", nil, nil),
    (")", "right", ")", ")"),
    ("\\rparen", "left", nil, nil),
    ("\\rparen", "right", "\\rparen", ")"),
    ("[", "left", "[", "["),
    ("[", "right", nil, nil),
    ("\\lbrack", "left", "\\lbrack", "["),
    ("\\lbrack", "right", nil, nil),
    ("]", "left", nil, nil),
    ("]", "right", "]", "]"),
    ("\\rbrack", "left", nil, nil),
    ("\\rbrack", "right", "\\rbrack", "]"),
    ("\\{", "left", "\\{", "{"),
    ("\\{", "right", nil, nil),
    ("\\lbrace", "left", "\\lbrace", "{"),
    ("\\lbrace", "right", nil, nil),
    ("\\}", "left", nil, nil),
    ("\\}", "right", "\\}", "}"),
    ("\\rbrace", "left", nil, nil),
    ("\\rbrace", "right", "\\rbrace", "}"),
    ("\\lfloor", "left", "\\lfloor", "⌊"),
    ("\\lfloor", "right", nil, nil),
    ("\\rfloor", "left", nil, nil),
    ("\\rfloor", "right", "\\rfloor", "⌋"),
    ("⌊", "left", "⌊", "⌊"),
    ("⌊", "right", nil, nil),
    ("⌋", "left", nil, nil),
    ("⌋", "right", "⌋", "⌋"),
    ("\\lceil", "left", "\\lceil", "⌈"),
    ("\\lceil", "right", nil, nil),
    ("\\rceil", "left", nil, nil),
    ("\\rceil", "right", "\\rceil", "⌉"),
    ("⌈", "left", "⌈", "⌈"),
    ("⌈", "right", nil, nil),
    ("⌉", "left", nil, nil),
    ("⌉", "right", "⌉", "⌉"),
    ("<", "left", nil, nil),
    ("<", "right", nil, nil),
    (">", "left", nil, nil),
    (">", "right", nil, nil),
    ("\\langle", "left", "\\langle", "⟨"),
    ("\\langle", "right", nil, nil),
    ("⟨", "left", "⟨", "⟨"),
    ("⟨", "right", nil, nil),
    ("\\rangle", "left", nil, nil),
    ("\\rangle", "right", "\\rangle", "⟩"),
    ("⟩", "left", nil, nil),
    ("⟩", "right", "⟩", "⟩"),
    ("\\lt", "left", nil, nil),
    ("\\lt", "right", nil, nil),
    ("\\gt", "left", nil, nil),
    ("\\gt", "right", nil, nil),
    ("\\lvert", "left", "\\lvert", "∣"),
    ("\\lvert", "right", nil, nil),
    ("\\rvert", "left", nil, nil),
    ("\\rvert", "right", "\\rvert", "∣"),
    ("\\lVert", "left", "\\lVert", "∥"),
    ("\\lVert", "right", nil, nil),
    ("\\rVert", "left", nil, nil),
    ("\\rVert", "right", "\\rVert", "∥"),
    ("\\lgroup", "left", "\\lgroup", "⟮"),
    ("\\lgroup", "right", nil, nil),
    ("\\rgroup", "left", nil, nil),
    ("\\rgroup", "right", "\\rgroup", "⟯"),
    ("⟮", "left", "⟮", "⟮"),
    ("⟮", "right", nil, nil),
    ("⟯", "left", nil, nil),
    ("⟯", "right", "⟯", "⟯"),
    ("\\lmoustache", "left", "\\lmoustache", "⎰"),
    ("\\lmoustache", "right", nil, nil),
    ("\\rmoustache", "left", nil, nil),
    ("\\rmoustache", "right", "\\rmoustache", "⎱"),
    ("⎰", "left", "⎰", "⎰"),
    ("⎰", "right", nil, nil),
    ("⎱", "left", nil, nil),
    ("⎱", "right", "⎱", "⎱"),
    ("/", "left", nil, nil),
    ("/", "right", nil, nil),
    ("\\backslash", "left", nil, nil),
    ("\\backslash", "right", nil, nil),
    ("|", "left", nil, nil),
    ("|", "right", nil, nil),
    ("\\vert", "left", nil, nil),
    ("\\vert", "right", nil, nil),
    ("\\|", "left", nil, nil),
    ("\\|", "right", nil, nil),
    ("\\Vert", "left", nil, nil),
    ("\\Vert", "right", nil, nil),
    ("\\uparrow", "left", nil, nil),
    ("\\uparrow", "right", nil, nil),
    ("\\Uparrow", "left", nil, nil),
    ("\\Uparrow", "right", nil, nil),
    ("\\downarrow", "left", nil, nil),
    ("\\downarrow", "right", nil, nil),
    ("\\Downarrow", "left", nil, nil),
    ("\\Downarrow", "right", nil, nil),
    ("\\updownarrow", "left", nil, nil),
    ("\\updownarrow", "right", nil, nil),
    ("\\Updownarrow", "left", nil, nil),
    ("\\Updownarrow", "right", nil, nil),
    (".", "left", nil, nil),
    (".", "right", nil, nil)
]



