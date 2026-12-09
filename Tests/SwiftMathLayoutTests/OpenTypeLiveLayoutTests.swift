import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources
import SwiftMathLayout

/// Actual B source -> real C projection/preparation/layout. No D drawing or
/// optical result is inferred. Requires E's explicit test resource dependency.
final class OpenTypeLiveLayoutTests: XCTestCase {
    private func document(_ source: String) throws -> ValidatedNotationDocument {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        let request = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"C16.actual."+source,revision:1),text:source,profile:.katex019)),
            registry:registry.identity,mode:.inline)
        guard case .compiled(let doc) = try TeXCompiler(registry:registry).compile(request) else {
            throw ContractError.invalid("Required actual B source rejected")
        }
        return doc
    }
    private func owner(_ count: Int = 1) throws -> OpenTypeFontProvider {
        try .init(data:OpenTypeMathResources.stixData(),identity:.stixO1(),maximumRequests:count)
    }
    private func request(_ doc: ValidatedNotationDocument, _ owner: OpenTypeFontProvider) throws -> LayoutRequest {
        try .init(notation:doc,profile:.openTypeO1,nominalSize:DrawingPoints(20),resources:owner.closure)
    }
    func testActualPublicSourceFirstFourSlicesPreserveDocumentNodesAndSTIXSizes() throws {
        let p = try owner(4); defer { try? p.close() }
        for (i,source) in ["x","x^2","x_i","x_i^2"].enumerated() {
            let doc = try document(source), projection = try OpenTypeSemanticProjector().project(doc)
            let input = try request(doc,p)
            let layout = try OpenTypeLayout(metrics:p.metrics,projection:projection,requestGate:p.requestGate)
            let result: LayoutResult = try p.perform(token:.init(id:"C16.live.\(i)",generation:1),request:input) { current in
                guard case .prepared = try current.prepare(.init(profile:input.profile,resources:input.resources)),
                      case .laidOut(let result) = try layout.layout(input) else { throw ContractError.invalid("O1 vertical slice unavailable") }
                return result
            }
            XCTAssertEqual(result.request.notation,doc)
            XCTAssertEqual(result.displayList.resources,p.closure)
            XCTAssertEqual(Set(result.displayList.knownNodes),Set(doc.draft.nodes.map(\.id)))
            let runs: [GlyphRun] = result.displayList.operations.compactMap { if case .glyphs(let run) = $0 { return run }; return nil }
            XCTAssertEqual(runs.count,[1,2,2,3][i])
            XCTAssertEqual(runs.map(\.pointSize.value).sorted(),([20.0]+Array(repeating:14.0,count:runs.count-1)).sorted())
            XCTAssertTrue(runs.allSatisfy { $0.font == p.metrics.identity.font.id && $0.node.map { id in doc.draft.nodes.contains { $0.id == id } } == true })
            if source.contains("^") { XCTAssertTrue(runs.contains { $0.glyphs.contains { $0.position.y.value > 0 } }) }
            if source.contains("_") { XCTAssertTrue(runs.contains { $0.glyphs.contains { $0.position.y.value < 0 } }) }
        }
    }
    func testCurrentRequestReentryStaleGenerationAndCloseGuardsUseActualBNotation() throws {
        let p = try owner(3); defer { try? p.close() }
        let input = try request(document("x"),p)
        var calls = 0
        let completed: Bool = try p.perform(token:.init(id:"C16.generation",generation:2),request:input) { current in
            XCTAssertThrowsError(try current.perform(token:.init(id:"nested",generation:1),request:input) { _ in true })
            _ = try current.withVerifiedFont(current.metrics.identity.font.id,pointSize:DrawingPoints(20)) { _ in calls += 1 }
            return true
        }
        XCTAssertTrue(completed); XCTAssertEqual(calls,1)
        XCTAssertThrowsError(try p.perform(token:.init(id:"C16.generation",generation:1),request:input) { _ in true })
        XCTAssertThrowsError(try p.withVerifiedFont(p.metrics.identity.font.id,pointSize:DrawingPoints(20)) { _ in calls += 1 })
        XCTAssertEqual(calls,1)
    }
    func testForgedSemanticScalarAndMixedOwnerSnapshotAreRejectedByRealBoundaries() throws {
        let a = try owner(), b = try owner(); defer { try? a.close(); try? b.close() }
        let doc = try document("x"), correct = try OpenTypeSemanticProjector().project(doc)
        let atoms = try correct.atoms.map { try OpenTypeSemanticAtom(nodeID:$0.nodeID,scalars:[0x1d434],atomClass:$0.atomClass,variant:$0.variant) }
        let forged = try OpenTypeSemanticProjection(document:doc,semanticMap:correct.semanticMap,producer:correct.producer,atoms:atoms)
        XCTAssertThrowsError(try OpenTypeLayout(metrics:a.metrics,projection:forged,requestGate:a.requestGate))
        XCTAssertThrowsError(try OpenTypeLayout(metrics:a.metrics,projection:correct,requestGate:b.requestGate))
    }
    func testCaughtNativeCallbackFailureStillInvalidatesTheWholeCurrentTransaction() throws {
        enum Stop: Error { case expected }
        let p = try owner(2); defer { try? p.close() }
        let input = try request(document("x"),p)
        var calls = 0
        XCTAssertThrowsError(try p.perform(token:.init(id:"callback",generation:1),request:input) { current in
            do {
                _ = try current.withVerifiedFont(current.metrics.identity.font.id,pointSize:DrawingPoints(20)) { _ in
                    calls += 1; throw Stop.expected
                }
            } catch { /* Deliberately caught: perform must still reject success. */ }
            return true
        })
        XCTAssertEqual(calls,1)
        XCTAssertThrowsError(try p.perform(token:.init(id:"callback",generation:2),request:input) { _ in true })
    }
}
