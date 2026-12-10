// B-owned source/Core controls. M's three named test files remain M-owned.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum StretchTables {
    static let stars = ["matrix*", "pmatrix*", "bmatrix*", "Bmatrix*", "vmatrix*", "Vmatrix*"]
    static let names = stars + ["subarray", "aligned", "gathered", "alignedat"]
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() }
    static func source(_ name: String, _ body: String = "a", _ argument: String = "") -> String {
        #"\begin{"# + name + "}" + argument + body + #"\end{"# + name + "}"
    }
    static func request(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        _ budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B12.stretch", revision: 1), text: source, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        _ budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let engine = MathEngine(compiler: TeXCompiler(registry: registry))
        guard case .completed(.compiled(let document)) = try engine.compile(request(source, registry, mode, budgets)) else {
            throw ContractError.invalid("Stretch facade source rejected: " + source)
        }
        #expect(document.draft.producer == .compatibilityCompiler(revision: "W13.B.TeX.tables.v2"))
        #expect(document.schemaVersion == 6 && document.draft.atomContractRevision == TableContract.revision)
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(document)) == document)
        for node in document.draft.nodes { try document.draft.sources.validate(node.origin) }
        return document
    }
    static func table(_ doc: ValidatedNotationDocument) throws -> ([[NodeID]], TableIntent) {
        for node in doc.draft.nodes { if case .table(let rows, let intent) = node.kind { return (rows, intent) } }
        throw ContractError.invalid("Missing stretch table")
    }
    static func export(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> (CoreExportBundle, XMLDocument) {
        let engine = MathEngine(exporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle))
        guard case .exported(let bundle) = try engine.export(doc) else { throw ContractError.invalid("Stretch facade Core did not export") }
        #expect(bundle.stylesheetRevision == "W13.B.Core.tables.v2" && bundle.notation == doc)
        #expect(bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
        #expect(bundle.diagnostics.contains { $0.featureID == "core-tables" && $0.code == .fidelityLoss && $0.severity == .warning })
        return (bundle, try XMLDocument(xmlString: bundle.markup))
    }
}







