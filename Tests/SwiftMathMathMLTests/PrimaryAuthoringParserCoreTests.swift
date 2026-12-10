// B-owned parser/direct-Core regression sources. M's four delegated target
// contract files/checker remain independent. Execution is recorded separately.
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

private enum PrimaryAuthoring {
    static func request(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        _ budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B13.primary", revision: 1), text: source, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        _ budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        guard case .completed(.compiled(let document)) = try MathEngine(compiler: TeXCompiler(registry: registry))
            .compile(request(source, registry, mode, budgets)) else { throw ContractError.invalid("Authoring source rejected: " + source) }
        #expect(document.schemaVersion == 7 && document.draft.atomContractRevision == AuthoringContract.revision)
        #expect(document.draft.producer == .compatibilityCompiler(revision: "W14.B.TeX.authoring.v1"))
        #expect(document.draft.sources.definitions.isEmpty)
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(document)) == document)
        for node in document.draft.nodes { try document.draft.sources.validate(node.origin) }
        return document
    }
    static func tables(_ doc: ValidatedNotationDocument) -> [(NotationNode, [[NodeID]], TableIntent)] {
        doc.draft.nodes.compactMap { node in
            if case .table(let rows, let intent) = node.kind { return (node, rows, intent) }
            return nil
        }
    }
    static func export(_ document: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> (CoreExportBundle, XMLDocument) {
        guard case .exported(let bundle) = try MathEngine(exporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle)).export(document) else {
            throw ContractError.invalid("Authoring Core did not export")
        }
        #expect(bundle.stylesheetRevision == "W14.B.Core.authoring.v1" && bundle.notation == document)
        #expect(bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
        return (bundle, try XMLDocument(xmlString: bundle.markup))
    }
    static func unsupportedCore(_ document: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws {
        guard case .unsupported(let errors) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(document, target: .candidate2025) else {
            Issue.record("Authored option was silently dropped by Core"); return
        }
        #expect(errors.map(\.code) == [.unsupportedFeature] && errors.allSatisfy { $0.backend == .core && !$0.spans.isEmpty })
    }
    static func source(_ name: String, _ body: String, _ argument: String? = nil) -> String {
        let config = argument ?? (["array", "darray"].contains(name) ? "{c}" : name == "subarray" ? "{c}" : name == "alignedat" ? "{1}" : "")
        return #"\begin{"# + name + "}" + config + body + #"\end{"# + name + "}"
    }
    static func authoredText(_ origin: NotationOrigin, _ document: ValidatedNotationDocument) throws -> String {
        let span = try #require(origin.spans.first)
        #expect(origin.spans.count == 1 && span.source == document.draft.sources.primary.key)
        return String(decoding: Array(document.draft.sources.primary.text.utf8)[span.start..<span.end], as: UTF8.self)
    }
    static func manual(_ authoring: TableAuthoringIntent, registry: RegistrySnapshot, budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let input = try request("a", registry, .inline, budgets), origin = try NotationOrigin(spans: [input.sources.primary.span(0..<1)])
        let cell = NodeID(rawValue: 0), table = NodeID(rawValue: 1)
        return try .init(.init(sources: input.sources, registry: registry.identity, mode: .inline, producer: .manualContractFixture(id: "B13.manual-control"),
            root: table, nodes: [.init(id: cell, kind: .row([]), origin: origin),
                .init(id: table, kind: .table(rows: [[cell]], intent: .init(environment: .array, columnAlignments: [.center], authoring: authoring)), origin: origin)],
            atomContractRevision: registry.manifest.atomContractRevision), budgets: budgets)
    }
}










