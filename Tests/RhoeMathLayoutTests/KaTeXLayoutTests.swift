import Foundation
import XCTest
import RhoeMathModel
import RhoeMathFontData
import RhoeMathAppleFonts
import RhoeMathLayout
import RhoeMathContractFixtures

final class KaTeXLayoutTests: XCTestCase {
    private func result(_ notation: ValidatedNotationDocument, provider: KaTeXFontProvider, size: Double = 20) throws -> LayoutResult {
        let request = try LayoutRequest(notation: notation, profile: .katex019, nominalSize: DrawingPoints(size), resources: provider.closure)
        guard case .laidOut(let value) = try KaTeXLayout(metrics: provider.metrics).layout(request) else {
            throw ContractError.invalid("Expected implemented layout")
        }
        return value
    }
    private func glyph(_ node: UInt32, _ list: DisplayList) throws -> GlyphRun {
        try XCTUnwrap(list.operations.compactMap { operation in
            if case .glyphs(let run) = operation, run.node?.rawValue == node { return run }; return nil
        }.first)
    }

    func testFractionRootAndCrampedScriptClearancesAgainstPinnedNumbers() throws {
        let provider = try KaTeXFontProvider(); defer { try? provider.close() }
        let notation = try ContractFixtures.notation(fixtureID: "g00-f03")
        let value = try result(notation, provider: provider), list = value.displayList
        // Independent pinned KaTeX __renderToDomTree numeric heights, not a raster verdict.
        XCTAssertEqual(list.metrics.ascent.value / 20, 1.32144, accuracy: 1e-10)
        XCTAssertEqual(list.metrics.descent.value / 20, 0.93, accuracy: 1e-10)
        XCTAssertEqual(list.metrics.mathAxis.value, 5)
        XCTAssertEqual(list.metrics.advance.value / 20, 3.7667544444444444, accuracy: 1e-10)
        let rule = try XCTUnwrap(list.operations.compactMap { operation -> MathRect? in
            if case .fillRule(let rect, let node) = operation, node?.rawValue == 0 { return rect }; return nil
        }.first)
        XCTAssertEqual(rule.height.value, 0.8, accuracy: 1e-10)
        XCTAssertEqual(rule.origin.y.value + rule.height.value / 2, 5, accuracy: 1e-10)
        let numerator = try glyph(3, list), one = try glyph(7, list), x = try glyph(10, list), sup = try glyph(11, list)
        XCTAssertGreaterThanOrEqual(numerator.glyphs[0].position.y.value - (rule.origin.y.value + rule.height.value), 2.4 - 1e-10)
        XCTAssertEqual(sup.pointSize.value, 14)
        XCTAssertEqual(sup.glyphs[0].position.y.value - x.glyphs[0].position.y.value, 0.289 * 20, accuracy: 1e-10)
        XCTAssertEqual(one.glyphs[0].position.y, x.glyphs[0].position.y)
        // Radicand top and radical vinculum must retain a positive clearance.
        let root = try XCTUnwrap(list.operations.compactMap { operation -> [PathElement]? in
            if case .fillPath(let path, let node) = operation, node?.rawValue == 4 { return path }; return nil
        }.first)
        let pathYs = root.flatMap { e -> [Double] in
            switch e { case .move(let p), .line(let p): return [p.y.value]
            case .cubic(let c1, let c2, let end): return [c1.y.value, c2.y.value, end.y.value]; case .close: return [] }
        }
        let top = try XCTUnwrap(pathYs.max())
        let radicandTop = sup.glyphs[0].position.y.value + 0.64444 * 14
        XCTAssertGreaterThan(top - 0.8 - radicandTop, 0.99)
        XCTAssertGreaterThanOrEqual(rule.origin.y.value - (top + 0.8), 2.4 - 1e-10)
        XCTAssertEqual(Set(list.knownNodes), Set(notation.draft.nodes.map(\.id)))
        XCTAssertEqual(value.request.notation.draft.producer, .manualContractFixture(id: "g00-f03.notation.v1"))
        XCTAssertEqual(list.producer, .layoutEngine(revision: KaTeXLayout.revision))
    }

    func testSumLimitsSideSubscriptAndPinnedNumericExtents() throws {
        let provider = try KaTeXFontProvider(); defer { try? provider.close() }
        let list = try result(ContractFixtures.notation(fixtureID: "g00-f05"), provider: provider).displayList
        XCTAssertEqual(list.metrics.ascent.value / 20, 1.828336, accuracy: 1e-10)
        XCTAssertEqual(list.metrics.descent.value / 20, 1.267113, accuracy: 1e-10)
        let sum = try glyph(2, list), upper = try glyph(9, list), lower = try glyph(5, list)
        XCTAssertEqual(sum.font, KaTeXFace.size2.fontID)
        XCTAssertGreaterThan(upper.glyphs[0].position.y.value, 20)
        XCTAssertLessThan(lower.glyphs[0].position.y.value, -20)
        XCTAssertEqual(try glyph(12, list).glyphs[0].position.y.value, -3, accuracy: 1e-10)
    }

    func testPairedScriptClearanceFromExplicitManualNotation() throws {
        let provider = try KaTeXFontProvider(); defer { try? provider.close() }
        let original = try ContractFixtures.notation(fixtureID: "g00-f03"), draft = original.draft
        let digit = try XCTUnwrap(draft.nodes.first { $0.id.rawValue == 11 })
        let lower = NotationNode(id: .init(rawValue: 50), kind: digit.kind, origin: digit.origin)
        // Explicit synthetic layout input; this is not the catalogue source's parse result.
        let nodes = draft.nodes.map { node in
            node.id.rawValue == 9 ? NotationNode(id: node.id,
                kind: .scripts(base: .init(rawValue: 10), lower: lower.id, upper: digit.id, placement: .side),
                origin: node.origin) : node
        } + [lower]
        let notation = try ValidatedNotationDocument(.init(sources: draft.sources, registry: draft.registry, mode: draft.mode,
            producer: .manualContractFixture(id: "C.tests.paired-script"), root: draft.root, nodes: nodes))
        let list = try result(notation, provider: provider).displayList
        let up = try glyph(11, list), down = try glyph(50, list)
        let gap = up.glyphs[0].position.y.value - (down.glyphs[0].position.y.value + 0.64444 * 14)
        XCTAssertEqual(gap, 4 * 0.04 * 20, accuracy: 1e-10)
    }

    func testDeterministicInspectionAndExactScalingPreserveInkAndAdvance() throws {
        let provider = try KaTeXFontProvider(); defer { try? provider.close() }
        let notation = try ContractFixtures.notation(fixtureID: "g00-f03")
        let a = try result(notation, provider: provider), b = try result(notation, provider: provider)
        XCTAssertEqual(try InspectionEncoding.encode(a), try InspectionEncoding.encode(b))
        XCTAssertEqual(try JSONDecoder().decode(LayoutResult.self, from: InspectionEncoding.encode(a)), a)
        let doubled = try result(notation, provider: provider, size: 40).displayList.metrics
        XCTAssertEqual(doubled.advance.value, a.displayList.metrics.advance.value * 2, accuracy: 1e-10)
        XCTAssertEqual(doubled.ascent.value, a.displayList.metrics.ascent.value * 2, accuracy: 1e-10)
        XCTAssertEqual(doubled.inkBounds.width.value, a.displayList.metrics.inkBounds.width.value * 2, accuracy: 1e-10)
        XCTAssertNotEqual(a.displayList.metrics.advance, a.displayList.metrics.inkBounds.width)
    }

    func testGeometryFollowsRootReferencesWithPermutedIDsAndSourceIdentity() throws {
        let provider = try KaTeXFontProvider(); defer { try? provider.close() }
        for fixtureID in ["g00-f03", "g00-f05"] {
            let control = try ContractFixtures.notation(fixtureID: fixtureID), draft = control.draft
            let ids = Dictionary(uniqueKeysWithValues: draft.nodes.enumerated().map {
                ($0.element.id, NodeID(rawValue: 10_000 + UInt32($0.offset) * 17))
            })
            func id(_ original: NodeID) throws -> NodeID { try XCTUnwrap(ids[original]) }
            func kind(_ original: NotationKind) throws -> NotationKind {
                switch original {
                case .atom, .largeOperator: return original
                case .row(let children): return .row(try children.map(id))
                case .group(let body): return .group(try id(body))
                case .fraction(let n, let d, let style, let bar):
                    return .fraction(numerator: try id(n), denominator: try id(d), style: style, bar: bar)
                case .radical(let body, let index): return .radical(radicand: try id(body), index: try index.map(id))
                case .scripts(let base, let lower, let upper, let placement):
                    return .scripts(base: try id(base), lower: try lower.map(id), upper: try upper.map(id), placement: placement)
                case .table(let rows, let intent):
                    return .table(rows: try rows.map { try $0.map(id) }, intent: intent)
                }
            }
            let source = SourceDocument(key: .init(documentID: "C02.identity-control/" + fixtureID, revision: 37),
                text: draft.sources.primary.text, profile: draft.sources.primary.profile)
            let nodes = try draft.nodes.reversed().map { node in
                XCTAssertTrue(node.origin.expansions.isEmpty) // These fixed controls use no expansion.
                let spans = node.origin.spans.map { SourceSpan(source: source.key, start: $0.start, end: $0.end) }
                return NotationNode(id: try id(node.id), kind: try kind(node.kind),
                    origin: .init(spans: spans, expansions: node.origin.expansions, recipeID: node.origin.recipeID))
            }
            let input = try ValidatedNotationDocument(.init(sources: .init(primary: source), registry: draft.registry,
                mode: draft.mode, producer: .manualContractFixture(id: "C02.permuted-control/" + fixtureID),
                root: id(draft.root), nodes: nodes), budgets: control.budgets)
            let original = try result(control, provider: provider), permuted = try result(input, provider: provider)
            XCTAssertEqual(permuted.request.notation, input) // Includes producer, archive, origins and node order.
            XCTAssertEqual(permuted.displayList.metrics, original.displayList.metrics)
            XCTAssertNotEqual(input.draft.root.rawValue, 0)
            let expected = try original.displayList.operations.map { operation -> DisplayOperation in
                switch operation {
                case .glyphs(let run): return .glyphs(.init(font: run.font, pointSize: run.pointSize,
                    glyphs: run.glyphs, node: try run.node.map(id)))
                case .fillRule(let rect, let node): return .fillRule(rect, node: try node.map(id))
                case .fillPath(let path, let node): return .fillPath(path, node: try node.map(id))
                case .pushState, .popState, .setFillColor, .transform, .clip: return operation
                }
            }
            XCTAssertEqual(permuted.displayList.operations, expected)
            XCTAssertEqual(Set(permuted.displayList.knownNodes), Set(nodes.map(\.id)))
        }
    }

    func testLargeRootUsesPinnedPathAndUnsupportedRequestsStayExplicit() throws {
        let provider = try KaTeXFontProvider(); defer { try? provider.close() }
        let original = try ContractFixtures.notation(fixtureID: "g00-f03"), draft = original.draft
        // Wrap the released notation, retaining its source and origins; no new source catalogue.
        let node = NotationNode(id: .init(rawValue: 100), kind: .radical(radicand: draft.root, index: nil), origin: draft.nodes[0].origin)
        let wrapped = try ValidatedNotationDocument(.init(sources: draft.sources, registry: draft.registry, mode: draft.mode,
            producer: draft.producer, root: node.id, nodes: draft.nodes + [node]))
        let large = try result(wrapped, provider: provider)
        XCTAssertEqual(large.displayList.operations.filter { if case .fillPath = $0 { true } else { false } }.count, 2)
        let taller = NotationNode(id: .init(rawValue: 101), kind: .radical(radicand: node.id, index: nil), origin: node.origin)
        let unsupported = try ValidatedNotationDocument(.init(sources: draft.sources, registry: draft.registry, mode: draft.mode,
            producer: draft.producer, root: taller.id, nodes: wrapped.draft.nodes + [taller]))
        let layout = KaTeXLayout(metrics: provider.metrics)
        let request = try LayoutRequest(notation: unsupported, profile: .katex019, nominalSize: DrawingPoints(20), resources: provider.closure)
        guard case .unsupported(let diagnostics) = try layout.layout(request) else { return XCTFail("Tall assembly is not implemented") }
        XCTAssertTrue(diagnostics[0].message.contains("Tall radical"))
        XCTAssertFalse(diagnostics[0].spans.isEmpty)
        let otherProfile = try LayoutRequest(notation: original, profile: .openTypeV1, nominalSize: DrawingPoints(20), resources: provider.closure)
        guard case .unsupported = try layout.layout(otherProfile) else { return XCTFail("OpenType stays separate") }
    }
}
