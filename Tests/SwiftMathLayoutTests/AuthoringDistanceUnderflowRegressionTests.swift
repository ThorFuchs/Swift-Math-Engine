import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Regression source released BEFORE the scoped production refusal. E runs these
/// on original joined261 bytes first; source review alone is not an observed failure.
final class AuthoringDistanceUnderflowRegressionTests: XCTestCase {
    private var evidence = C13AuthoringEvidence()
    private let tinyNominal = Double.leastNonzeroMagnitude * 64

    private func owner(_ registry: RegistrySnapshot, stretch: Bool) throws -> KaTeXFontProvider {
        try .init(context: stretch ? .authoringStretch : .authoringPrimary,
            operatorSelection: registry.operatorDelimiterSelection(), tableSelection: registry.tableSelection(),
            authoringSelection: registry.authoringSelection())
    }
    private func compiled(_ text: String, registry: RegistrySnapshot) throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "C13.underflow-source", revision: 1),
            text: text, profile: .katex019)), registry: registry.identity, mode: .inline)
        try evidence.emit(request, test: name, stage: "underflow-source-request")
        let result = try TeXCompiler(registry: registry).compile(request)
        try evidence.emit(C13AuthoringEvidence.Source(request: request, outcome: result), test: name, stage: "underflow-source")
        guard case .compiled(let doc) = result else { throw ContractError.invalid("Actual B underflow probe rejected") }
        XCTAssertEqual(doc.draft.producer, .compatibilityCompiler(revision: TeXCompiler(registry: registry).producerRevision))
        XCTAssertEqual(doc.draft.registry, registry.identity)
        for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
        return doc
    }
    private func manual(_ value: Double, unit: TableLengthUnit, registry: RegistrySnapshot) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key: .init(documentID: "C13.underflow-manual", revision: 1),
            text: "shared typed row distance; not a B source compilation", profile: .katex019)
        let origin = NotationOrigin(spans: [try source.span(0..<source.text.utf8.count)])
        let cell = NotationNode(id: .init(rawValue: 91), kind: .row([]), origin: origin, spaceIntent: .em)
        let root = NotationNode(id: .init(rawValue: 37), kind: .table(rows: [[cell.id]],
            intent: .init(environment: .matrix, columnAlignments: [.center],
                authoring: .init(rowDistances: [.init(row: 0, length: .init(value: value, unit: unit), origin: origin)]))), origin: origin)
        return try .init(.init(sources: .init(primary: source), registry: registry.identity, mode: .inline,
            producer: .manualContractFixture(id: "C13.underflow-typed"), root: root.id, nodes: [root, cell],
            atomContractRevision: AuthoringContract.revision))
    }
    private func outcome(_ doc: ValidatedNotationDocument, nominal: Double, owner: KaTeXFontProvider,
                         manual: Bool = false) throws -> NativeOutcome {
        let request = try LayoutRequest(notation: doc, profile: owner.context.layoutProfile,
            nominalSize: DrawingPoints(nominal), resources: owner.closure)
        try evidence.emit(request, test: name, stage: manual ? "underflow-typed-request-not-B" : "underflow-layout-request")
        let prepared = try owner.prepare(.init(profile: request.profile, resources: request.resources))
        try evidence.emit(prepared, test: name, stage: "underflow-preparation-not-constructor-timing")
        guard case .prepared = prepared else { throw ContractError.invalid("Exact underflow owner preparation required") }
        let result = try KaTeXLayout(metrics: owner.metrics).layout(request)
        try evidence.emit(C13AuthoringEvidence.Layout(request: request, outcome: result), test: name,
            stage: manual ? "underflow-typed-not-B-not-drawn" : "underflow-layout-not-drawn")
        return result
    }
    private func resourceExhausted(_ result: NativeOutcome, file: StaticString = #filePath, line: UInt = #line) {
        guard case .failed(let diagnostics) = result else { return XCTFail("Nonzero row distance silently converted to zero", file: file, line: line) }
        XCTAssertEqual(diagnostics.first?.code, .resourceExhausted, file: file, line: line)
    }
    func testRealBPositiveNonzeroDistanceThatRoundsToZeroFailsResourceExhausted() throws {
        let registry = try RegistrySnapshot.authoringStretch(), p = try owner(registry, stretch: true)
        defer { try? p.close() }
        XCTAssertGreaterThan(0.02 * tinyNominal, 0) // Existing physical-style guard admits the probe.
        let doc = try compiled(#"\begin{matrix}\quad\\[.000001pt]\end{matrix}"#, registry: registry)
        resourceExhausted(try outcome(doc, nominal: tinyNominal, owner: p))
    }
    func testRealBNegativeNonzeroDistanceThatRoundsToZeroFailsResourceExhausted() throws {
        let registry = try RegistrySnapshot.authoringStretch(), p = try owner(registry, stretch: true)
        defer { try? p.close() }
        let doc = try compiled(#"\begin{matrix}\quad\\[-.000001pt]\end{matrix}"#, registry: registry)
        resourceExhausted(try outcome(doc, nominal: tinyNominal, owner: p))
    }
    func testTypedPtAndExUnderflowFailsOnlyInStretchPreservingPrimaryAssociation() throws {
        let registry = try RegistrySnapshot.authoringStretch(), primary = try RegistrySnapshot.authoringPrimary()
        let p = try owner(registry, stretch: true), q = try owner(primary, stretch: false)
        defer { try? p.close(); try? q.close() }
        for unit in [TableLengthUnit.pt, .ex] {
            resourceExhausted(try outcome(manual(Double.leastNonzeroMagnitude, unit: unit, registry: registry), nominal: 20, owner: p, manual: true))
            guard case .laidOut(let old) = try outcome(manual(Double.leastNonzeroMagnitude, unit: unit, registry: primary),
                nominal: 20, owner: q, manual: true) else { return XCTFail("Historical primary arithmetic changed") }
            XCTAssertTrue(old.displayList.operations.isEmpty)
        }
    }
    func testExplicitZeroAndRepresentableUnitControlsRemainAvailable() throws {
        let registry = try RegistrySnapshot.authoringStretch(), p = try owner(registry, stretch: true)
        defer { try? p.close() }
        let sourceZero = try compiled(#"\begin{matrix}\quad\\[0pt]\end{matrix}"#, registry: registry)
        guard case .laidOut(let zero) = try outcome(sourceZero, nominal: tinyNominal, owner: p) else { return XCTFail("Explicit zero was rejected") }
        XCTAssertTrue(zero.displayList.operations.isEmpty)
        for unit in [TableLengthUnit.pt, .em, .ex] {
            for value in [0.0, 0.000001] {
                guard case .laidOut(let result) = try outcome(manual(value, unit: unit, registry: registry), nominal: 20, owner: p, manual: true) else {
                    return XCTFail("Zero or representable row distance rejected")
                }
                XCTAssertTrue(result.displayList.operations.isEmpty)
            }
        }
    }
}
