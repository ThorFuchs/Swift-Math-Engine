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
    private func document(_ text: String, registry: RegistrySnapshot, mode: MathMode = .inline) throws -> ValidatedNotationDocument {
        guard case .compiled(let doc) = try compile(text, registry: registry, mode: mode) else {
            throw ContractError.invalid("Actual B stretch input rejected: " + text)
        }
        XCTAssertEqual(doc.draft.registry, registry.identity); XCTAssertEqual(doc.schemaVersion, 7)
        XCTAssertEqual(doc.draft.producer, .compatibilityCompiler(revision: TeXCompiler(registry: registry).producerRevision))
        XCTAssertNotEqual(TeXCompiler(registry: registry).producerRevision, TeXCompiler(registry: try .authoringPrimary()).producerRevision)
        for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
        return doc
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
    private func laidOut(_ text: String, registry: RegistrySnapshot, owner: KaTeXFontProvider,
                         size: Double = 20, mode: MathMode = .inline) throws -> LayoutResult {
        guard case .laidOut(let result) = try outcome(document(text, registry: registry, mode: mode), owner: owner, size: size) else {
            throw ContractError.invalid("Required actual source stretch layout unavailable: " + text)
        }
        return result
    }
    private func manualSpace(_ intent: ExplicitSpaceIntent) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key: .init(documentID: "C13.stretch-manual", revision: 1), text: "explicit shared typed control; not B", profile: .katex019)
        let origin = NotationOrigin(spans: [try source.span(0..<source.text.utf8.count)])
        let id = NodeID(rawValue: 47)
        return try .init(.init(sources: .init(primary: source), registry: RegistrySnapshot.authoringStretchIdentity,
            mode: .inline, producer: .manualContractFixture(id: "C13.stretch-manual"), root: id,
            nodes: [.init(id: id, kind: .row([]), origin: origin, spaceIntent: intent)], atomContractRevision: AuthoringContract.revision))
    }

    func testExactAuthorityProducersClosureAndOldPrimaryRemainDistinct() throws {
        let r = try RegistrySnapshot.authoringStretch(), primary = try RegistrySnapshot.authoringPrimary()
        let p = try owner(r), q = try C13AuthoringSupport.owner(primary); defer { try? p.close(); try? q.close() }
        XCTAssertEqual(p.context.layoutProfile, .rhoeTeXAuthoringV2)
        XCTAssertEqual(p.producerRevision, KaTeXFontProvider.authoringStretchRevision)
        XCTAssertEqual(p.metrics.producerRevision, KaTeXMetrics.authoringStretchRevision)
        XCTAssertEqual(q.producerRevision, KaTeXFontProvider.authoringRevision)
        XCTAssertEqual(KaTeXLayout(metrics: q.metrics).producerRevision, KaTeXLayout.authoringRevision)
        XCTAssertEqual(p.closure, q.closure); XCTAssertEqual(p.closure.fonts.count, 19)
        XCTAssertEqual(p.metrics.faces.reduce(0) { $0 + p.metrics.preparationScalars(face: $1).count }, 1585)
        XCTAssertThrowsError(try KaTeXFontProvider(context: .authoringStretch, operatorSelection: primary.operatorDelimiterSelection(),
            tableSelection: primary.tableSelection(), authoringSelection: primary.authoringSelection()))
        XCTAssertThrowsError(try KaTeXFontProvider(context: .authoringPrimary, operatorSelection: r.operatorDelimiterSelection(),
            tableSelection: r.tableSelection(), authoringSelection: r.authoringSelection()))
        XCTAssertThrowsError(try KaTeXFontProvider(context: .authoringStretch, operatorSelection: r.operatorDelimiterSelection(),
            tableSelection: r.tableSelection(), authoringSelection: .init(registry: r.identity, tier: .primary)))
    }
    func testManualNegativeRootUnsupportedAndPositiveTypedTransactionUsesActualPhysicalOwner() throws {
        let r = try RegistrySnapshot.authoringStretch(), p = try owner(r); defer { try? p.close() }
        for intent in [ExplicitSpaceIntent.negativeThinMu, .negativeMediumMu, .negativeThickMu] {
            let doc = try manualSpace(intent)
            guard case .unsupported(let diagnostics) = try outcome(doc, owner: p, manual: true) else { return XCTFail("Net-negative manual root supported") }
            XCTAssertEqual(diagnostics.first?.code, .unsupportedFeature)
            XCTAssertEqual(diagnostics.first?.spans, doc.draft.nodes.first?.origin.spans)
        }
        let doc = try manualSpace(.em)
        var creating: UInt64 = 0; XCTAssertEqual(pthread_threadid_np(nil, &creating), 0)
        let value: NativeOutcome = try KaTeXPreparedTransaction.withOwner(context: .authoringStretch, registry: r.identity,
            schemaVersion: 7, notationProducer: doc.draft.producer, maximumRequests: 1,
            operatorSelection: r.operatorDelimiterSelection(), tableSelection: r.tableSelection(), authoringSelection: r.authoringSelection()) { transaction in
            let request = try LayoutRequest(notation: doc, profile: .rhoeTeXAuthoringV2, nominalSize: DrawingPoints(20), resources: transaction.closure)
            let token = RequestToken(id: "C13.stretch-manual-perform", generation: 1)
            try evidence.emit(C13AuthoringEvidence.PerformRequest(token: token, creatingThread: creating, context: .authoringStretch,
                request: request), test: name, stage: "stretch-actual-typed-perform-request")
            return try transaction.perform(token: token, request: request) { resources in
                var performing: UInt64 = 0; XCTAssertEqual(pthread_threadid_np(nil, &performing), 0); XCTAssertEqual(performing, creating)
                let result = try KaTeXLayout(metrics: resources.metrics).layout(request)
                try evidence.emit(C13AuthoringEvidence.Perform(token: token, creatingThread: creating, performingThread: performing,
                    context: .authoringStretch, providerRevision: resources.providerRevision, metricsRevision: resources.metrics.producerRevision,
                    request: request, outcome: result), test: name, stage: "stretch-actual-typed-owner-not-B-not-drawn")
                return result
            }
        }
        guard case .laidOut(let result) = value else { return XCTFail("Actual manual owner failed") }
        XCTAssertEqual(result.displayList.metrics.advance.value, 20)
    }
    func testManualSiblingTablesShareOneRequestDecorationAllowance() throws {
        let r = try RegistrySnapshot.authoringStretch(), p = try owner(r); defer { try? p.close() }
        let source = SourceDocument(key: .init(documentID: "C13.stretch-manual-budget", revision: 1),
            text: "two independent typed tables; not B source", profile: .katex019)
        let origin = NotationOrigin(spans: [try source.span(0..<source.text.utf8.count)])
        let ids = [71,19,83,23,97].map { NodeID(rawValue: UInt32($0)) }
        let metadata = TableAuthoringIntent(horizontalRules: [.init(boundary: 0, style: .dashed, origin: origin)])
        let nodes: [NotationNode] = [
            .init(id: ids[0],kind:.row([]),origin:origin,spaceIntent:.doubleEm),
            .init(id: ids[1],kind:.table(rows:[[ids[0]]],intent:.init(environment:.matrix,columnAlignments:[.center],authoring:metadata)),origin:origin),
            .init(id: ids[2],kind:.row([]),origin:origin,spaceIntent:.doubleEm),
            .init(id: ids[3],kind:.table(rows:[[ids[2]]],intent:.init(environment:.matrix,columnAlignments:[.center],authoring:metadata)),origin:origin),
            .init(id: ids[4],kind:.row([ids[1],ids[3]]),origin:origin)]
        for (limit, expectedSuccess) in [(7,false),(8,true)] {
            let doc = try ValidatedNotationDocument(.init(sources:.init(primary:source),registry:r.identity,mode:.inline,
                producer:.manualContractFixture(id:"C13.stretch-table-budget"),root:ids[4],nodes:nodes,
                atomContractRevision:AuthoringContract.revision),budgets:.init(drawOperations:limit))
            let value = try outcome(doc,owner:p,manual:true)
            if expectedSuccess {
                guard case .laidOut(let result) = value else { return XCTFail("Exact aggregate limit rejected") }
                XCTAssertEqual(result.displayList.operations.count,8)
            } else {
                guard case .failed(let diagnostics) = value else { return XCTFail("Sibling allowance restarted") }
                XCTAssertEqual(diagnostics.first?.code,.resourceExhausted)
            }
        }
    }
    func testAllFourNegativeAliasesAcrossStylesModesAndSizesRetainSignedMovement() throws {
        let r = try RegistrySnapshot.authoringStretch(), p = try owner(r); defer { try? p.close() }
        let inputs: [(String, Double)] = [(#"\!"#, -3), (#"\negthinspace"#, -3), (#"\negmedspace"#, -4), (#"\negthickspace"#, -5)]
        for mode in [MathMode.inline, .display] {
            for (style, quad, scale) in [(#"\textstyle "#,1.0,1.0),(#"\scriptstyle "#,1.171,0.7),(#"\scriptscriptstyle "#,1.472,0.5),(#"\displaystyle "#,1.0,1.0)] {
                for (input, mu) in inputs { for size in [20.0,40.0] {
                    let a = try laidOut("{"+style+"a"+input+" b}", registry:r, owner:p, size:size, mode:mode)
                    let b = try laidOut("{"+style+"ab}", registry:r, owner:p, size:size, mode:mode)
                    XCTAssertEqual(a.displayList.metrics.advance.value-b.displayList.metrics.advance.value, mu/18*quad*scale*size, accuracy:1e-10)
                }}
            }
        }
        for input in [#"\!"#, #"\!\!"#, #"\negmedspace"#, #"\negthickspace"#] {
            guard case .unsupported(let d) = try outcome(document(input, registry:r), owner:p) else { return XCTFail("Net-negative source root supported") }
            XCTAssertEqual(d.first?.code,.unsupportedFeature); XCTAssertFalse(d.first?.spans.isEmpty ?? true)
        }
        let zero = try laidOut(#"\,\!"#,registry:r,owner:p)
        XCTAssertEqual(zero.displayList.metrics.advance.value,0); XCTAssertTrue(zero.displayList.operations.isEmpty)
        let leftInk = try laidOut(#"\!a"#,registry:r,owner:p)
        XCTAssertLessThan(leftInk.displayList.metrics.inkBounds.origin.x.value,0)
        _ = try laidOut(#"{\!}\quad"#,registry:r,owner:p)
        for word in [#"\negthinspace"#, #"\negmedspace"#, #"\negthickspace"#] {
            guard case .rejected = try compile(#"{\textstyle a"#+word+"b}",registry:r) else {
                return XCTFail("Concatenated unselected control word was accepted")
            }
        }
    }
    func testNegativeIntrinsicChildrenReportActualOriginsInAllFiveBindings() throws {
        let r = try RegistrySnapshot.authoringStretch(), p = try owner(r); defer { try? p.close() }
        let cases = [#"\begin{matrix}\!\end{matrix}"#, #"\frac{\!}{a}"#, #"\frac{a}{\!}"#,
                     #"{\!}^{a}"#, #"a_{\!}"#, #"a^{\!}"#, #"\sqrt{\!}"#, #"\sqrt[\!]{a}"#,
                     #"\left(\!\right)"#, #"\left(\!\!\!\!\middle|\right)"#]
        for text in cases {
            let doc = try document(text, registry:r)
            guard case .unsupported(let diagnostics) = try outcome(doc,owner:p) else { return XCTFail("Negative intrinsic child disappeared: "+text) }
            let d = try XCTUnwrap(diagnostics.first)
            XCTAssertEqual(d.code,.unsupportedFeature); XCTAssertFalse(d.spans.isEmpty)
            XCTAssertTrue(doc.draft.nodes.contains { $0.origin.spans == d.spans })
        }
    }
    func testSignedRowDistancesDashMixedRepeatsAndBareCrUseRealBTree() throws {
        let r = try RegistrySnapshot.authoringStretch(), p = try owner(r); defer { try? p.close() }
        let cases = [#"\begin{matrix}a\\[-2pt]b\end{matrix}"#, #"\begin{matrix}a\\[-.2em]\end{matrix}"#,
                     #"\begin{smallmatrix}a\\[-.5ex]b\end{smallmatrix}"#,
                     #"\begin{array}{:c|:}\hline\hdashline a\\[-1pt]\hdashline\hline b\end{array}"#,
                     #"{\scriptstyle\begin{pmatrix}\hdashline a\\b\\\hline\end{pmatrix}}"#,
                     #"\begin{matrix}a\cr b\end{matrix}"#]
        for text in cases { for size in [20.0,40.0] {
            let doc = try document(text,registry:r)
            let tables = doc.draft.nodes.filter { if case .table = $0.kind { return true }; return false }
            XCTAssertEqual(tables.count,1)
            guard case .laidOut(let result) = try outcome(doc,owner:p,size:size) else { return XCTFail("Actual B stretch table unavailable") }
            for operation in result.displayList.operations {
                if case .fillRule(_,let node) = operation { XCTAssertTrue(tables.contains { $0.id == node }) }
            }
        }}
        let text = #"\begin{matrix}a\\[-100em]\end{matrix}"#
        guard case .unsupported = try outcome(document(text,registry:r),owner:p) else { return XCTFail("Negative logical total accepted") }
        guard case .rejected = try compile(#"\begin{matrix}a\cr[1pt]b\end{matrix}"#,registry:r) else { return XCTFail("cr optional distance silently activated") }
        // Preserve the original unrun positive-test inputs as explicit source
        // negatives under stretch, where the preceding dash is selected.
        for invalid in [#"{\scriptstyle\begin{pmatrix}\hdashline a\\b\hline\end{pmatrix}}"#,
                        #"\begin{array}{|c|}\hline a\\[1pt]b\hline\end{array}"#] {
            guard case .rejected(let diagnostics) = try compile(invalid,registry:r) else {
                return XCTFail("Interior-cell trailing rule was silently selected")
            }
            XCTAssertEqual(diagnostics.first?.code,.invalidSyntax)
        }
    }
    func testPrimaryPositiveControlsAndTwentyThreeTablesRemainPhysicalEquals() throws {
        let r = try RegistrySnapshot.authoringStretch(), q = try RegistrySnapshot.authoringPrimary()
        let p = try owner(r), old = try C13AuthoringSupport.owner(q); defer { try? p.close(); try? old.close() }
        var cases = [#"a\,b"#,#"\frac{a}{b}"#,#"\sum_{\substack{a\\b}}c"#,#"\begin{array}{|c|}\hline a\\[1pt]b\\\hline\end{array}"#]
        for environment in try r.tableSelection().environments {
            let argument = environment.isArray ? "{c}" : (environment == .subarray ? "{c}" : (environment == .alignedat ? "{1}" : ""))
            cases.append("\\begin{"+environment.rawValue+"}"+argument+"a\\\\b\\end{"+environment.rawValue+"}")
        }
        for text in cases {
            let a = try laidOut(text,registry:r,owner:p)
            let oldDoc = try documentWithoutStretchProducerAssertion(text,registry:q)
            guard case .laidOut(let b) = try KaTeXLayout(metrics:old.metrics).layout(.init(notation:oldDoc,profile:.rhoeTeXAuthoringV1,
                nominalSize:DrawingPoints(20),resources:old.closure)) else { return XCTFail("Primary control unavailable") }
            C13AuthoringSupport.physicallyEqual(a,b)
        }
    }
    private func documentWithoutStretchProducerAssertion(_ text:String,registry:RegistrySnapshot) throws -> ValidatedNotationDocument {
        guard case .compiled(let value) = try compile(text,registry:registry) else { throw ContractError.invalid("Primary conservation input rejected") }
        return value
    }
}
