import XCTest
import Darwin
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// B-dependent source controls are executed only after E joins B's actual stretch
/// producer. Manual controls below stay explicitly manual; no substitution.
final class AuthoringStretchLayoutTests: XCTestCase {
    private var evidence = C13AuthoringEvidence()
    private func owner(_ registry: RegistrySnapshot) throws -> KaTeXFontProvider {
        try .init(context: .authoringStretch, operatorSelection: registry.operatorDelimiterSelection(),
            tableSelection: registry.tableSelection(), authoringSelection: registry.authoringSelection())
    }
    private func compile(_ text: String, registry: RegistrySnapshot, mode: MathMode = .inline) throws -> CompileOutcome {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "C13.stretch-source", revision: 1),
            text: text, profile: .katex019)), registry: registry.identity, mode: mode)
        try evidence.emit(request, test: name, stage: "stretch-source-request")
        let result = try TeXCompiler(registry: registry).compile(request)
        try evidence.emit(C13AuthoringEvidence.Source(request: request, outcome: result), test: name, stage: "stretch-source")
        return result
    }
    private func outcome(_ doc: ValidatedNotationDocument, owner: KaTeXFontProvider, size: Double = 20,
                         manual: Bool = false) throws -> NativeOutcome {
        let request = try LayoutRequest(notation: doc, profile: owner.context.layoutProfile,
            nominalSize: DrawingPoints(size), resources: owner.closure)
        try evidence.emit(request, test: name, stage: manual ? "stretch-manual-typed-request-not-B" : "stretch-layout-request")
        let preparation = try owner.prepare(.init(profile: request.profile, resources: request.resources))
        try evidence.emit(preparation, test: name, stage: "stretch-preparation-not-constructor-timing")
        guard case .prepared = preparation else { throw ContractError.invalid("Actual stretch preparation required") }
        let value = try KaTeXLayout(metrics: owner.metrics).layout(request)
        try evidence.emit(C13AuthoringEvidence.Layout(request: request, outcome: value), test: name,
            stage: manual ? "stretch-manual-typed-not-B-not-drawn" : "stretch-layout-not-drawn")
        if case .laidOut(let result) = value {
            XCTAssertEqual(result.request, request); XCTAssertEqual(result.displayList.resources, request.resources)
            XCTAssertEqual(result.displayList.producer, .layoutEngine(revision: KaTeXLayout.authoringStretchRevision))
            XCTAssertEqual(Set(result.displayList.knownNodes), Set(doc.draft.nodes.map(\.id)))
        }
        return value
    }
    private func manualSpace(_ intent: ExplicitSpaceIntent) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key: .init(documentID: "C13.stretch-manual", revision: 1), text: "explicit shared typed control; not B", profile: .katex019)
        let origin = NotationOrigin(spans: [try source.span(0..<source.text.utf8.count)])
        let id = NodeID(rawValue: 47)
        return try .init(.init(sources: .init(primary: source), registry: RegistrySnapshot.authoringStretchIdentity,
            mode: .inline, producer: .manualContractFixture(id: "C13.stretch-manual"), root: id,
            nodes: [.init(id: id, kind: .row([]), origin: origin, spaceIntent: intent)], atomContractRevision: AuthoringContract.revision))
    }

    private func documentWithoutStretchProducerAssertion(_ text:String,registry:RegistrySnapshot) throws -> ValidatedNotationDocument {
        guard case .compiled(let value) = try compile(text,registry:registry) else { throw ContractError.invalid("Primary conservation input rejected") }
        return value
    }
}
