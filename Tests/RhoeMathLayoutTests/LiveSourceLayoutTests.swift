import Foundation
import Darwin
import XCTest
import RhoeMath
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathFixtureKit
import RhoeMathTeX
import RhoeMathFontData
import RhoeMathAppleFonts
import RhoeMathLayout
import RhoeMathContractFixtures

/// Live compiler integration. Fixed controls remain separate manual inputs.
/// No source parsing, native drawing or asynchronous owner transfer occurs here.
final class LiveSourceLayoutTests: XCTestCase {
    private func fixture(_ id: String) throws -> Fixture {
        let catalog = try FixtureCatalog.load()
        try FixtureCatalogAdmission.current().validate(catalog)
        return try XCTUnwrap(catalog.groups.flatMap(\.fixtures).first { $0.id == id })
    }

    private func compile(_ request: CompileRequest, using compiler: TeXCompiler) throws
        -> (CompilationAvailability, ValidatedNotationDocument) {
        let result = try MathEngine(compiler: compiler).compile(request)
        guard case .completed(.compiled(let notation)) = result else {
            throw ContractError.invalid("Live source did not compile: \(result)")
        }
        XCTAssertEqual(TeXCompiler.revision, "W01.B.TeX.v2")
        XCTAssertEqual(notation.draft.producer, .compatibilityCompiler(revision: TeXCompiler.revision))
        XCTAssertEqual(notation.draft.sources, request.sources)
        XCTAssertEqual(notation.draft.registry, request.registry)
        XCTAssertEqual(notation.draft.mode, request.mode)
        XCTAssertEqual(notation.budgets, request.budgets)
        for node in notation.draft.nodes {
            try notation.draft.sources.validate(node.origin)
            XCTAssertNotNil(node.origin.recipeID)
        }
        return (result, notation)
    }

    private func layout(_ notation: ValidatedNotationDocument, owner: KaTeXFontProvider) throws
        -> (ResourcePreparationOutcome, LayoutResult) {
        let engine = MathEngine(preparer: owner, layouter: KaTeXLayout(metrics: owner.metrics))
        let request = ResourcePreparationRequest(profile: .katex019, resources: owner.closure)
        let preparation = try engine.prepare(request)
        guard case .prepared(let receipt) = preparation else {
            throw ContractError.invalid("Real owner did not prepare its exact closure")
        }
        XCTAssertEqual(receipt.request, request)
        XCTAssertEqual(receipt.providerRevision, KaTeXFontProvider.revision)
        let input = try LayoutRequest(notation: notation, profile: .katex019,
            nominalSize: DrawingPoints(20), resources: owner.closure)
        guard case .laidOut(let result) = try engine.layout(input) else {
            throw ContractError.invalid("Live notation did not produce C layout")
        }
        XCTAssertEqual(result.request, input)
        XCTAssertEqual(result.request.notation, notation) // Full producer, nodes and origins.
        XCTAssertEqual(result.displayList.resources, owner.closure)
        XCTAssertEqual(result.displayList.budgets, notation.budgets)
        XCTAssertEqual(result.displayList.producer, .layoutEngine(revision: KaTeXLayout.revision))
        XCTAssertEqual(Set(result.displayList.knownNodes), Set(notation.draft.nodes.map(\.id)))
        return (preparation, result)
    }

    private func nodeMap(from actual: ValidatedNotationDocument, to control: ValidatedNotationDocument) throws
        -> [NodeID: NodeID] {
        let actualNodes = Dictionary(uniqueKeysWithValues: actual.draft.nodes.map { ($0.id, $0) })
        let controlNodes = Dictionary(uniqueKeysWithValues: control.draft.nodes.map { ($0.id, $0) })
        var pending = [(actual.draft.root, control.draft.root)]
        var map: [NodeID: NodeID] = [:]
        while let (a, c) = pending.popLast() {
            XCTAssertNil(map.updateValue(c, forKey: a))
            let an = try XCTUnwrap(actualNodes[a]), cn = try XCTUnwrap(controlNodes[c])
            XCTAssertEqual(an.kind.children.count, cn.kind.children.count)
            pending.append(contentsOf: zip(an.kind.children, cn.kind.children))
        }
        XCTAssertEqual(Set(map.keys), Set(actualNodes.keys))
        XCTAssertEqual(Set(map.values), Set(controlNodes.keys))
        // This relabels comparison data only. It does not alter the supplied documents.
        func id(_ value: NodeID) throws -> NodeID { try XCTUnwrap(map[value]) }
        for node in actual.draft.nodes {
            let kind: NotationKind
            switch node.kind {
            case .atom, .largeOperator: kind = node.kind
            case .row(let children): kind = .row(try children.map(id))
            case .group(let body): kind = .group(try id(body))
            case .fraction(let n, let d, let style, let bar):
                kind = .fraction(numerator: try id(n), denominator: try id(d), style: style, bar: bar)
            case .radical(let body, let index): kind = .radical(radicand: try id(body), index: try index.map(id))
            case .scripts(let base, let lower, let upper, let placement):
                kind = .scripts(base: try id(base), lower: try lower.map(id), upper: try upper.map(id), placement: placement)
            case .table(let rows, let intent):
                kind = .table(rows: try rows.map { try $0.map(id) }, intent: intent)
            }
            XCTAssertEqual(kind, try XCTUnwrap(controlNodes[id(node.id)]).kind)
        }
        return map
    }

    private func operations(_ list: DisplayList, mapping: [NodeID: NodeID]) throws -> [DisplayOperation] {
        func id(_ original: NodeID) throws -> NodeID { try XCTUnwrap(mapping[original]) }
        return try list.operations.map { operation in
            switch operation {
            case .glyphs(let run): return .glyphs(.init(font: run.font, pointSize: run.pointSize,
                glyphs: run.glyphs, node: try run.node.map(id)))
            case .fillRule(let rect, let node): return .fillRule(rect, node: try node.map(id))
            case .fillPath(let path, let node): return .fillPath(path, node: try node.map(id))
            case .pushState, .popState, .setFillColor, .transform, .clip: return operation
            }
        }
    }

    private func record(_ name: String, request: CompileRequest, compilation: CompilationAvailability,
                        preparation: ResourcePreparationOutcome, result: LayoutResult, thread: UInt64,
                        mapping: [NodeID: NodeID] = [:]) throws {
        // Optional evidence sink for an explicitly invoked test run; no production hook/cache.
        guard let path = ProcessInfo.processInfo.environment["RHOE_C03_EVIDENCE_DIR"] else { return }
        let directory = URL(fileURLWithPath: path).appendingPathComponent(name)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try InspectionEncoding.encode(request).write(to: directory.appendingPathComponent("request.json"))
        try InspectionEncoding.encode(compilation).write(to: directory.appendingPathComponent("compilation.json"))
        try InspectionEncoding.encode(preparation).write(to: directory.appendingPathComponent("preparation.json"))
        try InspectionEncoding.encode(result).write(to: directory.appendingPathComponent("layout.json"))
        let metadata: [String: Any] = ["input": "live B-v2 compile through MathEngine", "creatingThreadID": thread,
            "samePhysicalThreadChecked": true, "rootID": result.request.notation.draft.root.rawValue,
            "sourceUTF8SHA256": NativeEvidenceDigest.bytes(Data(request.sources.primary.text.utf8)),
            "nodeMappingToManualControl": mapping.map { ["live": $0.key.rawValue, "manual": $0.value.rawValue] }
                .sorted { $0["live"]! < $1["live"]! },
            "drawingExecutedInThisCTest": false, "comparison": "notRun"]
        try JSONSerialization.data(withJSONObject: metadata, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("scope.json"))
    }

    func testCanonicalLiveV2GeometryAndFullProvenanceAgainstSeparateFixedControls() throws {
        let registry = try RegistrySnapshot.firstSlice(), compiler = TeXCompiler(registry: registry)
        for id in ["g00-f03", "g00-f05"] {
            let f = try fixture(id)
            let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: f.id, revision: 1),
                text: f.source, profile: .katex019)), registry: registry.identity, mode: f.displayMode ? .display : .inline)
            let (compilation, notation) = try compile(request, using: compiler)
            var thread: UInt64 = 0
            XCTAssertEqual(pthread_threadid_np(nil, &thread), 0)
            let owner = try KaTeXFontProvider()
            defer { try? owner.close() }
            let (preparation, actual) = try layout(notation, owner: owner)
            let control = try ContractFixtures.notation(fixtureID: id)
            let (_, fixed) = try layout(control, owner: owner)
            XCTAssertNotEqual(notation.draft.producer, control.draft.producer)
            let mapping = try nodeMap(from: notation, to: control)
            XCTAssertEqual(actual.displayList.metrics, fixed.displayList.metrics)
            XCTAssertEqual(try operations(actual.displayList, mapping: mapping), fixed.displayList.operations)
            // Same C02 pinned render-tree annotations, tolerance in ems, not pixels/ink.
            XCTAssertEqual(actual.displayList.metrics.ascent.value / 20, id == "g00-f03" ? 1.32144 : 1.828336, accuracy: 1e-10)
            XCTAssertEqual(actual.displayList.metrics.descent.value / 20, id == "g00-f03" ? 0.93 : 1.267113, accuracy: 1e-10)
            var after: UInt64 = 0
            XCTAssertEqual(pthread_threadid_np(nil, &after), 0)
            XCTAssertEqual(after, thread)
            try record("canonical-" + id, request: request, compilation: compilation,
                preparation: preparation, result: actual, thread: thread, mapping: mapping)
            try owner.close()
        }
    }

    func testEditedLiveSourceRecomputesGeometryAndPreservesRevisionBudgetAfterProfileRejection() throws {
        let f = try fixture("g00-f03"), registry = try RegistrySnapshot.firstSlice()
        let compiler = TeXCompiler(registry: registry)
        let source = SourceDocument(key: .init(documentID: f.id, revision: 1), text: f.source, profile: .katex019)
        let originalRequest = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .display)
        let (_, originalNotation) = try compile(originalRequest, using: compiler)
        // A test edit from the real catalogue, compiled by B; C never interprets the source.
        let editedText = f.source.replacingOccurrences(of: "x", with: "n")
        XCTAssertNotEqual(editedText, f.source)
        let editedSource = SourceDocument(key: .init(documentID: f.id, revision: 2), text: editedText, profile: .katex019)
        let budgets = EngineBudgets(sourceBytes: 4096, tokens: 2048, expansionSteps: 500, nodes: 1024, depth: 64, drawOperations: 4096)
        let editedRequest = try CompileRequest(sources: .init(primary: editedSource), registry: registry.identity, mode: .display, budgets: budgets)
        let (compilation, editedNotation) = try compile(editedRequest, using: compiler)
        var thread: UInt64 = 0
        XCTAssertEqual(pthread_threadid_np(nil, &thread), 0)
        let owner = try KaTeXFontProvider()
        defer { try? owner.close() }
        let (_, original) = try layout(originalNotation, owner: owner)
        let engine = MathEngine(layouter: KaTeXLayout(metrics: owner.metrics))
        let wrongProfile = try LayoutRequest(notation: editedNotation, profile: .openTypeV1,
            nominalSize: DrawingPoints(20), resources: owner.closure)
        guard case .unsupported(let diagnostics) = try engine.layout(wrongProfile) else {
            return XCTFail("A non-KaTeX profile must remain unsupported")
        }
        XCTAssertEqual(diagnostics.first?.code, .resourceMismatch)
        let (preparation, edited) = try layout(editedNotation, owner: owner)
        XCTAssertEqual(edited.request.notation.draft.sources.primary, editedSource)
        XCTAssertEqual(edited.displayList.budgets, budgets)
        XCTAssertNotEqual(edited.displayList.metrics.advance, original.displayList.metrics.advance)
        let n = try XCTUnwrap(editedNotation.draft.nodes.first { node in
            if case .atom(text: "n", role: .identifier, atomClass: _, variant: .italic) = node.kind { true } else { false }
        })
        let run = try XCTUnwrap(edited.displayList.operations.compactMap { op -> GlyphRun? in
            if case .glyphs(let run) = op, run.node == n.id { return run }; return nil
        }.first)
        XCTAssertEqual(run.glyphs.first?.glyph, owner.metrics.glyph(110, face: .mathItalic)?.glyph)
        XCTAssertNotEqual(run.glyphs.first?.glyph, owner.metrics.glyph(120, face: .mathItalic)?.glyph)
        var after: UInt64 = 0
        XCTAssertEqual(pthread_threadid_np(nil, &after), 0)
        XCTAssertEqual(after, thread)
        try record("edited-g00-f03", request: editedRequest, compilation: compilation,
            preparation: preparation, result: edited, thread: thread)
        try owner.close()
    }
}
