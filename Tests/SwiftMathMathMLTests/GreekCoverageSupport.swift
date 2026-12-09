import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

// Independent finite semantic expectations transcribed from the pinned symbols.ts
// registrations/macros.ts, cross-checked against final A05 provenance. These are
// research inputs, not a second registry/catalogue or a parser implementation.
enum GreekCoverage {
    struct Entry {
        let batch: String
        let input: String
        let text: String
        let variant: MathVariant
        let face: KaTeXAtomFace
    }
    static let capitals: [(String, String)] = [
        ("Gamma", "Γ"), ("Delta", "Δ"), ("Theta", "Θ"), ("Lambda", "Λ"), ("Xi", "Ξ"),
        ("Pi", "Π"), ("Sigma", "Σ"), ("Upsilon", "Υ"), ("Phi", "Φ"), ("Psi", "Ψ"), ("Omega", "Ω")
    ]
    static let latinCapitals: [(String, String, String)] = [
        ("Alpha", "Α", "A"), ("Beta", "Β", "B"), ("Epsilon", "Ε", "E"), ("Zeta", "Ζ", "Z"),
        ("Eta", "Η", "H"), ("Iota", "Ι", "I"), ("Kappa", "Κ", "K"), ("Mu", "Μ", "M"),
        ("Nu", "Ν", "N"), ("Omicron", "Ο", "O"), ("Rho", "Ρ", "P"), ("Tau", "Τ", "T"), ("Chi", "Χ", "X")
    ]
    static let lowercase: [(String, String)] = [
        ("alpha", "α"), ("beta", "β"), ("gamma", "γ"), ("delta", "δ"), ("epsilon", "ϵ"),
        ("zeta", "ζ"), ("eta", "η"), ("theta", "θ"), ("iota", "ι"), ("kappa", "κ"),
        ("lambda", "λ"), ("mu", "μ"), ("nu", "ν"), ("xi", "ξ"), ("omicron", "ο"),
        ("pi", "π"), ("rho", "ρ"), ("sigma", "σ"), ("tau", "τ"), ("upsilon", "υ"),
        ("phi", "ϕ"), ("chi", "χ"), ("psi", "ψ"), ("omega", "ω"), ("varepsilon", "ε"),
        ("vartheta", "ϑ"), ("varpi", "ϖ"), ("varrho", "ϱ"), ("varsigma", "ς"), ("varphi", "φ")
    ]
    static var registered: [Entry] {
        capitals.flatMap { name, scalar in ["\\" + name, scalar].map {
            Entry(batch: "G1", input: $0, text: scalar, variant: .normal, face: .mainRegular)
        }} + latinCapitals.map { _, input, output in
            Entry(batch: "G1", input: input, text: output, variant: .normal, face: .mainRegular)
        } + lowercase.flatMap { name, scalar in ["\\" + name, scalar].map {
            Entry(batch: "G2", input: $0, text: scalar, variant: .italic, face: .mathItalic)
        }} + [Entry(batch: "G3", input: "\\digamma", text: "ϝ", variant: .normal, face: .amsRegular),
              Entry(batch: "G3", input: "ϝ", text: "ϝ", variant: .normal, face: .amsRegular),
              Entry(batch: "G3", input: "\\varkappa", text: "ϰ", variant: .normal, face: .amsRegular)]
    }
    static var aliases: [Entry] {
        capitals.map { name, scalar in
            Entry(batch: "G4", input: "\\var" + name, text: scalar, variant: .italic, face: .mainItalic)
        } + latinCapitals.map { name, _, text in
            Entry(batch: "G5", input: "\\" + name, text: text, variant: .normal, face: .mainRegular)
        } + [Entry(batch: "G6", input: "\\thetasym", text: "ϑ", variant: .italic, face: .mathItalic)]
    }
    static var all: [Entry] { registered + aliases }
    static func expectedDefinition(_ input: String) -> (target: String, replacement: String, line: Int)? {
        if let index = capitals.firstIndex(where: { "\\var" + $0.0 == input }) {
            let target = "\\" + capitals[index].0
            return (target, "\\mathit{" + target + "}", 357 + index)
        }
        let lines = [856, 857, 866, 906, 867, 875, 877, 884, 886, 887, 895, 902, 859]
        if let index = latinCapitals.firstIndex(where: { "\\" + $0.0 == input }) {
            let target = latinCapitals[index].2
            return (target, "\\mathrm{" + target + "}", lines[index])
        }
        if input == "\\thetasym" { return ("\\vartheta", "\\vartheta", 903) }
        return nil
    }
    static func require(_ condition: Bool, _ message: String) throws {
        if !condition { throw ContractError.invalid("B06 independent check: " + message) }
    }
    static func request(_ text: String, registry: RegistrySnapshot, mode: MathMode = .display,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B06.research", revision: 6),
            text: text, profile: .katex019)), registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ request: CompileRequest, registry: RegistrySnapshot) throws -> ValidatedNotationDocument {
        guard case .compiled(let document) = try TeXCompiler(registry: registry).compile(request) else {
            throw ContractError.invalid("B06 expected actual compilation: " + request.sources.primary.text)
        }
        return document
    }
    static func core(_ document: ValidatedNotationDocument, registry: RegistrySnapshot) throws -> CoreExportBundle {
        guard case .exported(let bundle) = try CoreExporter(registry: registry).export(document, target: .candidate2025) else {
            throw ContractError.invalid("B06 expected actual direct Core")
        }
        return bundle
    }
    static func checked(_ entry: Entry, registry: RegistrySnapshot, mode: MathMode) throws
        -> (CompileRequest, ValidatedNotationDocument, CoreExportBundle) {
        let req = try request(entry.input, registry: registry, mode: mode)
        let doc = try compile(req, registry: registry)
        try require(doc.schemaVersion == 2 && doc.draft.nodes.count == 1, "schema/root atom")
        let atom = doc.draft.nodes[0]
        try require(doc.draft.root == atom.id && atom.kind == .atom(text: entry.text, role: .identifier,
            atomClass: .ordinary, variant: entry.variant) && atom.compatibilityFace == entry.face, "independent atom tuple")
        try require(doc.draft.sources == req.sources && doc.draft.registry == req.registry && doc.draft.mode == mode
            && doc.budgets == req.budgets && doc.draft.producer == .compatibilityCompiler(revision: TeXCompiler.greekRevision),
            "exact request/new producer")
        let authored = try req.sources.primary.span(0..<entry.input.utf8.count)
        try require(atom.origin.spans == [authored], "exact authored span")
        if let expected = expectedDefinition(entry.input) {
            try require(atom.origin.expansions.count == 1, "one finite expansion")
            let expansion = atom.origin.expansions[0]
            guard let pinned = expansion.pinnedDefinition else { throw ContractError.invalid("Missing pinned definition") }
            try require(expansion.macroName == entry.input && expansion.invocation == authored && expansion.definition == nil,
                        "exact invocation is distinct from external definition")
            try require(pinned.target == expected.target && pinned.replacement.text.utf8.elementsEqual(expected.replacement.utf8)
                && pinned.line == expected.line && pinned.text.utf8.elementsEqual(entry.text.utf8)
                && pinned.compatibilityFace == entry.face && pinned.variant == entry.variant
                && pinned.path == "src/macros.ts" && pinned.blobSHA == "02532b2d49256c9c55a5c9ad88c2d0735ee1b58f",
                "independent pinned wrapper/definition facts")
            try require(pinned.replacement.key.documentID == "katex:" + EngineContract.katexCommit + ":src/macros.ts:" + entry.input
                && pinned.replacement.key.revision == 1 && pinned.replacement.profile == .katex019
                && pinned.definitionSpan == pinned.replacement.span(0..<expected.replacement.utf8.count)
                && doc.draft.sources.definitions.isEmpty, "definition coordinates do not mutate caller archive")
        } else { try require(atom.origin.expansions.isEmpty, "registered input is not a macro expansion") }
        try require(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc,
                    "schema2 validated roundtrip")
        let output = try core(doc, registry: registry)
        try require(output.notation == doc && output.css.isEmpty && output.resourceDependencies.isEmpty
            && output.stylesheetRevision == CoreExporter.greekRevision && output.coreSnapshot == .candidate2025,
            "independent direct Core identity")
        let xml = try XMLDocument(xmlString: output.markup)
        let mi = try xml.nodes(forXPath: "//*[local-name()='mi']")
        try require(mi.count == 1, "one Core identifier")
        guard let element = mi.first as? XMLElement else { throw ContractError.invalid("Missing Core mi") }
        try require(element.stringValue?.utf8.elementsEqual(entry.text.utf8) == true
            && element.sm02Attribute(forName: "mathvariant")?.stringValue == (entry.variant == .normal ? "normal" : nil)
            && element.sm02Attribute(forName: "data-compatibility-face")?.stringValue == entry.face.rawValue, "Core scalar/variant")
        let origin = try JSONDecoder().decode(NotationOrigin.self,
            from: Data((element.sm02Attribute(forName: "data-origin")?.stringValue ?? "").utf8))
        try require(origin == atom.origin, "serialized actual provenance")
        let annotation = try xml.nodes(forXPath: "//*[local-name()='annotation']").first
        try require(annotation?.stringValue?.utf8.elementsEqual(entry.input.utf8) == true, "inert exact source annotation")
        return (req, doc, output)
    }
    static func rejected(_ text: String, registry: RegistrySnapshot, code: Diagnostic.Code,
                         budgets: EngineBudgets = .init()) throws {
        let req = try request(text, registry: registry, budgets: budgets)
        guard case .rejected(let diagnostics) = try TeXCompiler(registry: registry).compile(req) else {
            throw ContractError.invalid("Unexpected source success: " + text)
        }
        try require(diagnostics.first?.code == code, "distinct diagnostic for " + text)
        for diagnostic in diagnostics { for span in diagnostic.spans { try req.sources.primary.validate(span) } }
    }
}
