import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

final class IndexedRootTests: XCTestCase {
    private func radical(_ notation: ValidatedNotationDocument) throws -> (NodeID, NodeID?) {
        let root = try XCTUnwrap(notation.draft.nodes.first { $0.id == notation.draft.root })
        guard case .radical(let body, let index) = root.kind else { throw ContractError.invalid("Control root is not radical") }
        return (body, index)
    }

    func testLiveSelectedCanonicalIndexedRootsPreserveActualDegreeNodesAndProvenance() throws {
        let registry = try RegistrySnapshot.selected()
        for id in ["g04-f07", "g04-f10"] {
            let f = try C04Support.fixture(id), thread = try C04Support.thread()
            XCTAssertEqual(f.expected.rawValue, "accept")
            let (request, compilation, notation) = try C04Support.compile(f.source, id: id, registry: registry,
                mode: f.displayMode ? .display : .inline)
            let (_, index) = try radical(notation)
            XCTAssertNotNil(index)
            let owner = try KaTeXFontProvider(); defer { try? owner.close() }
            let result = try C04Support.layout(notation, owner: owner)
            let three = try C04Support.glyph(C04Support.atom("3", in: notation), in: result)
            XCTAssertEqual(three.pointSize.value, 10)
            XCTAssertEqual(three.font, KaTeXFace.main.fontID)
            XCTAssertEqual(three.glyphs[0].position.x.value, 5.0 / 18 * 20, accuracy: 1e-10)
            // Independent pinned render-tree numeric extents captured before the port.
            let height = id == "g04-f07" ? 0.828320 : 0.849155
            let depth = id == "g04-f07" ? 0.211680 : 0.190845
            XCTAssertEqual(result.displayList.metrics.ascent.value / 20, height, accuracy: 1e-10)
            XCTAssertEqual(result.displayList.metrics.descent.value / 20, depth, accuracy: 1e-10)
            XCTAssertEqual(three.glyphs[0].position.y.value / 20, 0.6 * (height - depth), accuracy: 1e-10)
            XCTAssertEqual(result.displayList.producer, .layoutEngine(revision: "W01.C.katex-layout.v2"))
            XCTAssertEqual(try C04Support.thread(), thread)
            try C04Support.record("indexed-" + id, request: request, compilation: compilation,
                result: result, thread: thread, input: "live canonical B-v2 source with selected registry; root admission pending E")
            try owner.close()
        }
    }

    func testAbsentPresentEmptyAndNonemptyDegreesHaveDistinctHorizontalGeometryInDisplayAndText() throws {
        let registry = try RegistrySnapshot.selected(), thread = try C04Support.thread()
        let owner = try KaTeXFontProvider(); defer { try? owner.close() }
        for mode: MathMode in [.display, .inline] {
            var inputs: [ValidatedNotationDocument] = [], results: [LayoutResult] = []
            for (label, text) in [("absent", "\\sqrt{x}"), ("empty", "\\sqrt[]{x}"), ("nonempty", "\\sqrt[3]{x}")] {
                let (request, compilation, notation) = try C04Support.compile(text, id: "C04." + label, registry: registry, mode: mode)
                let result = try C04Support.layout(notation, owner: owner)
                inputs.append(notation); results.append(result)
                XCTAssertEqual(result.displayList.metrics.ascent.value / 20, mode == .display ? 0.849155 : 0.800280, accuracy: 1e-10)
                XCTAssertEqual(result.displayList.metrics.descent.value / 20, mode == .display ? 0.190845 : 0.239720, accuracy: 1e-10)
                try C04Support.record(label + "-" + mode.rawValue, request: request, compilation: compilation,
                    result: result, thread: thread, input: "explicit live B-v2 test control; not a canonical catalogue row")
            }
            XCTAssertNil(try radical(inputs[0]).1)
            XCTAssertNotNil(try radical(inputs[1]).1)
            XCTAssertGreaterThan(inputs[1].draft.nodes.count, inputs[0].draft.nodes.count)
            let absent = results[0].displayList.metrics.advance.value
            // Pinned CSS 5mu/-10mu: empty degree contributes no width but keeps the kerns.
            XCTAssertEqual(results[1].displayList.metrics.advance.value, absent - 5.0 / 18 * 20, accuracy: 1e-10)
            XCTAssertEqual(results[2].displayList.metrics.advance.value, absent - 5.0 / 18 * 20 + 0.5 * 10, accuracy: 1e-10)
            XCTAssertLessThan(results[1].displayList.metrics.inkBounds.origin.x.value, 0)
            for i in [1, 2] {
                let x = try C04Support.glyph(C04Support.atom("x", in: inputs[i]), in: results[i])
                let plainX = try C04Support.glyph(C04Support.atom("x", in: inputs[0]), in: results[0])
                XCTAssertEqual(x.glyphs[0].position.x.value - plainX.glyphs[0].position.x.value,
                    results[i].displayList.metrics.advance.value - absent, accuracy: 1e-10)
            }
        }
        XCTAssertEqual(try C04Support.thread(), thread)
        try owner.close()
    }

    func testFractionScriptDegreesCrampedBodyAndEmptyRadicandAgainstIndependentReference() throws {
        let registry = try RegistrySnapshot.selected(), thread = try C04Support.thread()
        let owner = try KaTeXFontProvider(); defer { try? owner.close() }
        // Actual unchanged pinned JS render-tree values, captured before C's implementation.
        let controls: [(String, String, Double, Double, Double, Double)] = [
            ("fraction-degree", "\\sqrt[{\\frac{1}{2}}]{x}", 0.910706, 0.190845, 0.852056, 0.239720),
            ("script-degree", "\\sqrt[{x_2^3}]{x}", 0.919206, 0.190845, 0.860556, 0.239720),
            ("cramped-body", "\\sqrt[3]{x^2}", 1.003929, 0.036071, 0.955054, 0.084946),
            ("empty-body", "\\sqrt[3]{}", 0.849375, 0.190625, 0.800500, 0.239500),
            ("fraction-body", "\\sqrt[3]{\\frac{1}{2}}", 1.651595, 0.788405, 1.235054, 0.604946)
        ]
        for (label, text, dh, dd, th, td) in controls {
            for mode: MathMode in [.display, .inline] {
                let (request, compilation, notation) = try C04Support.compile(text, id: "C04." + label, registry: registry, mode: mode)
                let result = try C04Support.layout(notation, owner: owner)
                XCTAssertEqual(result.displayList.metrics.ascent.value / 20, mode == .display ? dh : th, accuracy: 1e-10)
                XCTAssertEqual(result.displayList.metrics.descent.value / 20, mode == .display ? dd : td, accuracy: 1e-10)
                if label == "cramped-body" {
                    let two = try C04Support.glyph(C04Support.atom("2", in: notation), in: result)
                    XCTAssertEqual(two.pointSize.value, 14)
                    XCTAssertEqual(two.glyphs[0].position.y.value, 0.289 * 20, accuracy: 1e-10)
                }
                try C04Support.record(label + "-" + mode.rawValue, request: request, compilation: compilation,
                    result: result, thread: thread, input: "explicit live B-v2 compound-degree/body control; not a canonical fixture")
            }
        }
        XCTAssertEqual(try C04Support.thread(), thread)
        try owner.close()
    }

    func testUnsupportedScriptAndTallRootsAndExhaustedDrawBudgetRemainExplicit() throws {
        let registry = try RegistrySnapshot.selected(), owner = try KaTeXFontProvider()
        defer { try? owner.close() }
        let (_, _, size4) = try C04Support.compile("\\sqrt[3]{\\frac{\\frac{1}{2}}{\\frac{1}{2}}}", id: "C04.size4", registry: registry)
        let size4Result = try C04Support.layout(size4, owner: owner)
        XCTAssertEqual(size4Result.displayList.metrics.ascent.value / 20, 1.883875, accuracy: 1e-10)
        XCTAssertEqual(size4Result.displayList.metrics.descent.value / 20, 1.156125, accuracy: 1e-10)
        let cases = [
            ("script-root", "x_{\\sqrt[3]{x}}", "script styles"),
            ("degree-root", "\\sqrt[{\\sqrt{x}}]{x}", "script styles"),
            // Independent pinned reference selects sqrtTall here; the earlier
            // double-fraction control selects Size4 and correctly remains supported.
            ("tall-root", "\\sqrt[3]{\\sqrt{\\frac{1}{\\sqrt{1+x^2}}}}", "Tall radical")
        ]
        for (id, source, message) in cases {
            let (_, _, notation) = try C04Support.compile(source, id: "C04." + id, registry: registry)
            let request = try LayoutRequest(notation: notation, profile: .katex019, nominalSize: DrawingPoints(20), resources: owner.closure)
            guard case .unsupported(let diagnostics) = try KaTeXLayout(metrics: owner.metrics).layout(request) else {
                return XCTFail("Explicit unsupported expected for " + id)
            }
            XCTAssertEqual(diagnostics.first?.code, .unsupportedFeature)
            XCTAssertTrue(diagnostics.first?.message.contains(message) == true)
            XCTAssertFalse(diagnostics.first?.spans.isEmpty ?? true)
        }
        let (_, _, notation) = try C04Support.compile("\\sqrt[3]{x}", id: "C04.budget", registry: registry,
            budgets: .init(drawOperations: 2))
        let request = try LayoutRequest(notation: notation, profile: .katex019, nominalSize: DrawingPoints(20), resources: owner.closure)
        guard case .failed(let diagnostics) = try KaTeXLayout(metrics: owner.metrics).layout(request) else { return XCTFail("Budget must fail") }
        XCTAssertEqual(diagnostics.first?.code, .resourceExhausted)
        // The catalogue's invalid unbraced radical remains a source rejection, never layout input.
        let invalid = try C04Support.fixture("g15-f09")
        let compile = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: invalid.id, revision: 1),
            text: invalid.source, profile: .katex019)), registry: registry.identity, mode: .display)
        let outcome = try SwiftMathTeX.TeXCompiler(registry: registry).compile(compile)
        guard case .rejected(let diagnostics) = outcome else { return XCTFail("g15-f09 must stay source rejected") }
        XCTAssertEqual(diagnostics.first?.code, .invalidSyntax)
        try owner.close()
    }

    func testIndexedRootFollowsPermutedIDsAndScalesAdvanceInkAndPlacements() throws {
        let registry = try RegistrySnapshot.selected(), f = try C04Support.fixture("g04-f07")
        let (_, _, live) = try C04Support.compile(f.source, id: f.id, registry: registry)
        let ids = Dictionary(uniqueKeysWithValues: live.draft.nodes.enumerated().map { ($0.element.id, NodeID(rawValue: 9000 + UInt32($0.offset) * 23)) })
        func id(_ value: NodeID) throws -> NodeID { try XCTUnwrap(ids[value]) }
        let nodes = try live.draft.nodes.reversed().map { node -> NotationNode in
            let kind: NotationKind
            switch node.kind {
            case .atom, .largeOperator: kind = node.kind
            case .row(let children): kind = .row(try children.map(id))
            case .group(let body): kind = .group(try id(body))
            case .radical(let body, let index): kind = .radical(radicand: try id(body), index: try index.map(id))
            default: throw ContractError.invalid("Unexpected kind in this explicit permuted control")
            }
            return NotationNode(id: try id(node.id), kind: kind, origin: node.origin)
        }
        let manual = try ValidatedNotationDocument(.init(sources: live.draft.sources, registry: live.draft.registry,
            mode: live.draft.mode, producer: .manualContractFixture(id: "C04.permuted-indexed-root"), root: id(live.draft.root), nodes: nodes))
        let owner = try KaTeXFontProvider(); defer { try? owner.close() }
        let actual = try C04Support.layout(live, owner: owner), permuted = try C04Support.layout(manual, owner: owner)
        XCTAssertEqual(permuted.displayList.metrics, actual.displayList.metrics)
        let expected = try actual.displayList.operations.map { op -> DisplayOperation in
            switch op {
            case .glyphs(let r): return .glyphs(.init(font: r.font, pointSize: r.pointSize, glyphs: r.glyphs, node: try r.node.map(id)))
            case .fillPath(let path, let node): return .fillPath(path, node: try node.map(id))
            default: throw ContractError.invalid("Unexpected operation")
            }
        }
        XCTAssertEqual(permuted.displayList.operations, expected)
        let doubled = try C04Support.layout(live, owner: owner, size: 40)
        XCTAssertEqual(doubled.displayList.metrics.advance.value, actual.displayList.metrics.advance.value * 2, accuracy: 1e-10)
        XCTAssertEqual(doubled.displayList.metrics.ascent.value, actual.displayList.metrics.ascent.value * 2, accuracy: 1e-10)
        XCTAssertEqual(doubled.displayList.metrics.inkBounds.origin.x.value, actual.displayList.metrics.inkBounds.origin.x.value * 2, accuracy: 1e-10)
        try owner.close()
    }
}
