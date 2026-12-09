import XCTest
import Darwin
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Direct shared-schema controls, explicitly separate from actual B-source tests.
final class AuthoringTypedLayoutTests: XCTestCase {
    private var evidence = C13AuthoringEvidence()
    private func space(_ value: ExplicitSpaceIntent, style: MathStyle = .text,
                       mode: MathMode = .inline) throws -> ValidatedNotationDocument {
        let command: String
        switch value {
        case .thinMu: command = #"\thinspace"#
        case .mediumMu: command = #"\medspace"#
        case .thickMu: command = #"\thickspace"#
        case .halfEm: command = #"\enspace"#
        case .em: command = #"\quad"#
        case .doubleEm: command = #"\qquad"#
        case .negativeThinMu: command = #"\!"#
        case .negativeMediumMu: command = #"\negmedspace"#
        case .negativeThickMu: command = #"\negthickspace"#
        }
        let token: String
        switch style { case .display: token = #"\displaystyle "#; case .text: token = #"\textstyle "#
        case .script: token = #"\scriptstyle "#; case .scriptScript: token = #"\scriptscriptstyle "# }
        let prefix = "{" + token, text = prefix + command + "}"
        let source = SourceDocument(key: .init(documentID: "C13.typed-space." + value.rawValue + "." + String(describing: style), revision: 1), text: text, profile: .katex019)
        let origin = NotationOrigin(spans: [try source.span(prefix.utf8.count..<(prefix.utf8.count + command.utf8.count))])
        let leaf = NotationNode(id: .init(rawValue: 91), kind: .row([]), origin: origin, spaceIntent: value)
        let root = NotationNode(id: .init(rawValue: 37), kind: .row([leaf.id]),
            origin: .init(spans: [try source.span(0..<text.utf8.count)]), mathStyle: style)
        return try .init(.init(sources: .init(primary: source), registry: RegistrySnapshot.authoringPrimaryIdentity,
            mode: mode, producer: .manualContractFixture(id: "C13.shared-typed-only"), root: root.id,
            nodes: [root, leaf], atomContractRevision: AuthoringContract.revision))
    }
    private func table(_ authoring: TableAuthoringIntent?, empty: Bool = false) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key: .init(documentID: "C13.typed-table", revision: 1), text: "C13 direct typed metadata fixture; not a TeX compilation", profile: .katex019)
        let origin = NotationOrigin(spans: [try source.span(0..<source.text.utf8.count)])
        let cell = NotationNode(id: .init(rawValue: 91), kind: .row([]), origin: origin)
        let root = NotationNode(id: .init(rawValue: 37), kind: .table(rows: empty ? [] : [[cell.id]],
            intent: .init(environment: .array, columnAlignments: empty ? [] : [.center], authoring: authoring)), origin: origin)
        return try .init(.init(sources: .init(primary: source), registry: RegistrySnapshot.authoringPrimaryIdentity,
            mode: .inline, producer: .manualContractFixture(id: "C13.shared-typed-only"), root: root.id,
            nodes: empty ? [root] : [root, cell], atomContractRevision: AuthoringContract.revision))
    }
    private func origin() throws -> NotationOrigin {
        let s = SourceDocument(key: .init(documentID: "C13.typed-table", revision: 1), text: "C13 direct typed metadata fixture; not a TeX compilation", profile: .katex019)
        return .init(spans: [try s.span(0..<s.text.utf8.count)])
    }
    private func outcome(_ doc: ValidatedNotationDocument, _ provider: KaTeXFontProvider,
                         size: Double = 20) throws -> NativeOutcome {
        let request = try LayoutRequest(notation: doc, profile: provider.context.layoutProfile,
                                       nominalSize: DrawingPoints(size), resources: provider.closure)
        try evidence.emit(request, test: name, stage: "typed-layout-request-not-B")
        let value = try KaTeXLayout(metrics: provider.metrics).layout(request)
        try evidence.emit(C13AuthoringEvidence.Layout(request: request, outcome: value), test: name, stage: "typed-layout-not-B-not-drawn")
        return value
    }
    func testAllSixPositiveRecipesUseRealSharedSchemaAndPreparedMetricsAtEachStyle() throws {
        let r = try RegistrySnapshot.authoringPrimary(), p = try C13AuthoringSupport.owner(r)
        defer { try? p.close() }
        let values: [(ExplicitSpaceIntent, Double, Bool)] = [(.thinMu, 3, true), (.mediumMu, 4, true),
            (.thickMu, 5, true), (.halfEm, 0.5, false), (.em, 1, false), (.doubleEm, 2, false)]
        for mode in [MathMode.inline, .display] { for style in [MathStyle.display, .text, .script, .scriptScript] {
            for (value, amount, mu) in values { for size in [20.0, 40.0] {
                let doc = try space(value, style: style, mode: mode)
                XCTAssertEqual(doc.schemaVersion, 7)
                guard case .laidOut(let result) = try outcome(doc, p, size: size) else { return XCTFail("Positive shared space unavailable") }
                let scale = style == .script ? 0.7 : (style == .scriptScript ? 0.5 : 1)
                let quad = style == .script ? 1.171 : (style == .scriptScript ? 1.472 : 1)
                XCTAssertEqual(value.value, amount); XCTAssertEqual(value.unit == .mu, mu)
                let expected = mu ? amount * quad / 18 * size * scale : amount * size
                XCTAssertEqual(result.displayList.metrics.advance.value, expected, accuracy: 1e-10)
                XCTAssertTrue(result.displayList.operations.isEmpty)
            }}
        }}
    }
    func testReservedTypedNegativeSpacesAndTableOptionsAreExplicitlyUnsupported() throws {
        let p = try C13AuthoringSupport.owner(RegistrySnapshot.authoringPrimary()); defer { try? p.close() }
        for value in [ExplicitSpaceIntent.negativeThinMu, .negativeMediumMu, .negativeThickMu] {
            guard case .unsupported(let d) = try outcome(space(value), p) else { return XCTFail("Reserved negative accepted") }
            XCTAssertEqual(d.first?.code, .unsupportedFeature); XCTAssertFalse(d.first?.spans.isEmpty ?? true)
        }
        let o = try origin()
        let cases = [TableAuthoringIntent(rowDistances: [.init(row: 0, length: .init(value: -1, unit: .em), origin: o)]),
                     .init(horizontalRules: [.init(boundary: 0, style: .dashed, origin: o)]),
                     .init(horizontalRules: [.init(boundary: 0, style: .solid, origin: o), .init(boundary: 0, style: .solid, origin: o)]),
                     .init(verticalRules: [.init(boundary: 0, style: .dashed, origin: o)]),
                     .init(verticalRules: [.init(boundary: 0, style: .solid, origin: o), .init(boundary: 0, style: .solid, origin: o)])]
        for a in cases {
            guard case .unsupported(let d) = try outcome(table(a), p) else { return XCTFail("Reserved table option accepted") }
            XCTAssertEqual(d.first?.code, .unsupportedFeature); XCTAssertEqual(d.first?.spans, o.spans)
        }
    }
    func testZeroSpanRuleIsUnsupportedWhileRuleFreeEmptyTableRemainsValid() throws {
        let p = try C13AuthoringSupport.owner(RegistrySnapshot.authoringPrimary()); defer { try? p.close() }
        let a = TableAuthoringIntent(horizontalRules: [.init(boundary: 0, style: .solid, origin: try origin())])
        guard case .unsupported(let d) = try outcome(table(a, empty: true), p) else { return XCTFail("Zero span disappeared") }
        XCTAssertEqual(d.first?.code, .unsupportedFeature); XCTAssertTrue(d.first?.message.contains("zero") == true)
        guard case .laidOut(let empty) = try outcome(table(nil, empty: true), p) else { return XCTFail("Empty control changed") }
        XCTAssertEqual(empty.displayList.metrics.advance.value, 0); XCTAssertTrue(empty.displayList.operations.isEmpty)
    }
    func testSharedStructuralValidationRejectsOffGridNonfiniteAndConflictingMetadata() throws {
        let o = try origin()
        XCTAssertThrowsError(try table(.init(rowDistances: [.init(row: 1, length: .init(value: 1, unit: .em), origin: o)])))
        XCTAssertThrowsError(try table(.init(rowDistances: [.init(row: 0, length: .init(value: .nan, unit: .pt), origin: o)])))
        XCTAssertThrowsError(try table(.init(horizontalRules: [.init(boundary: 2, style: .solid, origin: o)])))
        XCTAssertThrowsError(try table(.init(verticalRules: [.init(boundary: 2, style: .solid, origin: o)])))
        XCTAssertThrowsError(try table(.init(horizontalRules: Array(repeating: .init(boundary: 0, style: .solid, origin: o), count: 9))))
    }
    func testAuthorityGuardsPrecedeLoadingAndResourcesConserveTheNineteenFaceClosure() throws {
        let r = try RegistrySnapshot.authoringPrimary(), a = try r.authoringSelection()
        XCTAssertThrowsError(try KaTeXFontProvider(context: .authoringPrimary, operatorSelection: r.operatorDelimiterSelection(), tableSelection: r.tableSelection()))
        XCTAssertThrowsError(try KaTeXFontProvider(context: .authoringPrimary, operatorSelection: r.operatorDelimiterSelection(), tableSelection: r.tableSelection(), authoringSelection: .init(registry: r.identity, tier: .stretch)))
        XCTAssertThrowsError(try KaTeXFontProvider(context: .tablesStretch, operatorSelection: r.operatorDelimiterSelection(), tableSelection: r.tableSelection(), authoringSelection: a))
        let p = try C13AuthoringSupport.owner(r), q = try C13AuthoringSupport.owner(RegistrySnapshot.tablesStretch(), authoring: false)
        defer { try? p.close(); try? q.close() }
        XCTAssertEqual(p.closure, q.closure); XCTAssertEqual(p.closure.fonts.count, 19)
        XCTAssertEqual(p.metrics.faces.reduce(0) { $0 + p.metrics.preparationScalars(face: $1).count }, 1585)
        XCTAssertEqual(p.producerRevision, KaTeXFontProvider.authoringRevision)
        XCTAssertEqual(p.metrics.producerRevision, KaTeXMetrics.authoringRevision)
    }
    func testPreparedTransactionUsesTheSameFullAuthoringIdentityAndRealRequestTokens() throws {
        let r = try RegistrySnapshot.authoringPrimary(), docs = try [space(.thinMu), space(.em)]
        var creatingThread: UInt64 = 0
        XCTAssertEqual(pthread_threadid_np(nil, &creatingThread), 0)
        let outcomes: [NativeOutcome] = try KaTeXPreparedTransaction.withOwner(context: .authoringPrimary,
            registry: r.identity, schemaVersion: 7, notationProducer: docs[0].draft.producer, maximumRequests: 2,
            operatorSelection: r.operatorDelimiterSelection(), tableSelection: r.tableSelection(), authoringSelection: r.authoringSelection()) { owner in
            try docs.enumerated().map { index, doc in
                let request = try LayoutRequest(notation: doc, profile: .rhoeTeXAuthoringV1, nominalSize: DrawingPoints(20), resources: owner.closure)
                let token = RequestToken(id: "C13.actual-typed-owner", generation: UInt64(index))
                try evidence.emit(C13AuthoringEvidence.PerformRequest(token: token, creatingThread: creatingThread,
                    context: .authoringPrimary, request: request), test: name, stage: "actual-typed-perform-request")
                return try owner.perform(token: token, request: request) { resources in
                    guard case .prepared = try resources.prepare(.init(profile: request.profile, resources: request.resources)) else { throw ContractError.invalid("Actual preparation required") }
                    var performingThread: UInt64 = 0
                    XCTAssertEqual(pthread_threadid_np(nil, &performingThread), 0)
                    XCTAssertEqual(performingThread, creatingThread)
                    let value = try KaTeXLayout(metrics: resources.metrics).layout(request)
                    try evidence.emit(C13AuthoringEvidence.Perform(token: token, creatingThread: creatingThread,
                        performingThread: performingThread, context: .authoringPrimary,
                        providerRevision: resources.providerRevision, metricsRevision: resources.metrics.producerRevision,
                        request: request, outcome: value), test: name, stage: "actual-typed-owner-perform-not-drawn")
                    return value
                }
            }
        }
        XCTAssertEqual(outcomes.count, 2)
        for value in outcomes { guard case .laidOut = value else { return XCTFail("Typed owner layout failed") } }
    }
}
