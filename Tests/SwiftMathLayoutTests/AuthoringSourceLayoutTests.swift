import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Actual B source documents -> real C provider/layout. Never substitutes manual
/// notation, Core output, reconstructed node IDs or renderer geometry.
final class AuthoringSourceLayoutTests: XCTestCase {
    private var evidence = C13AuthoringEvidence()
    private func compile(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode) throws -> CompileOutcome {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "C13.live-source", revision: 1), text: source, profile: .katex019)),
                                         registry: registry.identity, mode: mode)
        try evidence.emit(request, test: name, stage: "source-request")
        let value = try TeXCompiler(registry: registry).compile(request)
        try evidence.emit(C13AuthoringEvidence.Source(request: request, outcome: value), test: name, stage: "source")
        return value
    }
    private func doc(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode) throws -> ValidatedNotationDocument {
        guard case .compiled(let value) = try compile(source, registry, mode) else {
            throw ContractError.invalid("Required live authoring source rejected: " + source)
        }
        XCTAssertEqual(value.schemaVersion, registry.manifest.schemaVersion)
        XCTAssertEqual(value.draft.atomContractRevision, registry.manifest.atomContractRevision)
        XCTAssertEqual(value.draft.sources.primary.text, source); XCTAssertEqual(value.draft.mode, mode)
        XCTAssertEqual(value.draft.registry, registry.identity)
        XCTAssertEqual(value.draft.producer, .compatibilityCompiler(revision: TeXCompiler(registry: registry).producerRevision))
        if registry.manifest.authoring != nil {
            let historical = [TeXCompiler.revision, TeXCompiler.greekRevision, TeXCompiler.symbolsRevision,
                TeXCompiler.fontStyleRevision, TeXCompiler.operatorDelimiterRevision,
                TeXCompiler.tablesRevision, TeXCompiler.tablesStretchRevision]
            XCTAssertFalse(historical.contains(TeXCompiler(registry: registry).producerRevision), "New schema must not carry an old source producer")
        }
        for node in value.draft.nodes { try value.draft.sources.validate(node.origin) }
        return value
    }
    private func layout(_ doc: ValidatedNotationDocument, _ size: Double, _ owner: KaTeXFontProvider) throws -> LayoutResult {
        let request = try LayoutRequest(notation: doc, profile: owner.context.layoutProfile, nominalSize: DrawingPoints(size), resources: owner.closure)
        try evidence.emit(request, test: name, stage: "layout-request")
        guard case .prepared(let preparation) = try owner.prepare(.init(profile: owner.context.layoutProfile, resources: owner.closure)) else {
            throw ContractError.invalid("Real authoring preparation required")
        }
        try evidence.emit(preparation, test: name, stage: "preparation-not-constructor-timing")
        let outcome = try KaTeXLayout(metrics: owner.metrics).layout(request)
        try evidence.emit(C13AuthoringEvidence.Layout(request: request, outcome: outcome), test: name, stage: "layout-not-drawn")
        guard case .laidOut(let value) = outcome else { throw ContractError.invalid("Required authoring layout unavailable") }
        XCTAssertEqual(value.request, request); XCTAssertEqual(value.displayList.resources, owner.closure)
        XCTAssertEqual(value.displayList.producer, .layoutEngine(revision: KaTeXLayout(metrics: owner.metrics).producerRevision))
        XCTAssertEqual(Set(value.displayList.knownNodes), Set(doc.draft.nodes.map(\.id)))
        return value
    }
    private func onlyTable(_ doc: ValidatedNotationDocument) throws -> (node: NotationNode, rows: [[NodeID]], intent: TableIntent) {
        let values = doc.draft.nodes.compactMap { node -> (NotationNode, [[NodeID]], TableIntent)? in
            if case .table(let rows, let intent) = node.kind { return (node, rows, intent) }; return nil
        }
        XCTAssertEqual(values.count, 1)
        return try XCTUnwrap(values.first)
    }
    private func tableSource(_ environment: TableEnvironment, _ body: String, twoColumns: Bool = true) -> String {
        let argument: String
        if environment.isArray { argument = twoColumns ? "{cc}" : "{c}" }
        else if environment == .subarray { argument = "{c}" }
        else if environment == .alignedat { argument = "{1}" }
        else { argument = "" }
        return "\\begin{\(environment.rawValue)}" + argument + body + "\\end{\(environment.rawValue)}"
    }
}
