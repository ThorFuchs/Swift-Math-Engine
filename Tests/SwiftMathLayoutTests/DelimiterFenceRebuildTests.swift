import Darwin
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
@testable import SwiftMathLayout

final class DelimiterFenceRebuildTests: XCTestCase {
    private func owner(_ registry: RegistrySnapshot) throws -> KaTeXFontProvider {
        try .init(context: .featuresPrimaryDotless,
            operatorSelection: registry.operatorDelimiterSelection(), tableSelection: registry.tableSelection(),
            authoringSelection: registry.authoringSelection(), featureSelection: registry.featureSelection())
    }

    private func compile(_ text: String, registry: RegistrySnapshot, mode: MathMode = .inline,
                         key: String = "C21.fence-rebuild") throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources: .init(primary: .init(
            key: .init(documentID: "\(key).\(mode)", revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: mode)
        guard case .compiled(let document) = try TeXCompiler(registry: registry).compile(request) else {
            throw ContractError.invalid("C21 required actual fence source did not compile")
        }
        XCTAssertEqual(document.draft.sources, request.sources)
        return document
    }

    private func withWorker(_ body: (Worker, NotationOrigin) throws -> Void) throws {
        let registry = try RegistrySnapshot.featuresPrimaryDotless(), provider = try owner(registry)
        defer { try? provider.close() }
        let thread = pthread_self(), document = try compile("x", registry: registry)
        let request = try LayoutRequest(notation: document, profile: provider.context.layoutProfile,
            nominalSize: DrawingPoints(20), resources: provider.closure)
        let origin = try XCTUnwrap(document.draft.nodes.first).origin
        try body(Worker(request: request, metrics: provider.metrics), origin)
        XCTAssertNotEqual(pthread_equal(thread, pthread_self()), 0)
    }

    /// Fixed internal state controls, not source-produced trees or a native-stack measurement.
    func testFixedUnchangedDepth128AndDepth129StateRefusal() throws {
        try withWorker { worker, origin in
            for depth in [128, 129] {
                let ids = (0..<depth).map { NodeID(rawValue: UInt32(71 + $0 * 17)) }
                var nodes: [NodeID: NotationNode] = [:], styles: [NodeID: Style] = [:], boxes: [NodeID: Box] = [:]
                for i in ids.indices {
                    let kind: NotationKind = i + 1 < ids.count ? .group(ids[i + 1])
                        : .atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic)
                    nodes[ids[i]] = .init(id: ids[i], kind: kind, origin: origin)
                    styles[ids[i]] = .init(level: 1, cramped: false)
                    var box = Box(); box.width = 7; box.height = 3; box.depth = 2
                    boxes[ids[i]] = box
                }
                if depth == 128 {
                    let result = try worker.rebuildFenceBody(ids[0], replacements: [:], nodes: nodes, styles: styles, boxes: boxes)
                    XCTAssertFalse(result.changed)
                    XCTAssertEqual(result.box.width.bitPattern, 7.0.bitPattern)
                    XCTAssertEqual(result.box.height.bitPattern, 3.0.bitPattern)
                    XCTAssertEqual(result.box.depth.bitPattern, 2.0.bitPattern)
                } else {
                    XCTAssertThrowsError(try worker.rebuildFenceBody(ids[0], replacements: [:], nodes: nodes, styles: styles, boxes: boxes)) {
                        guard case ContractError.invalid(let message) = $0 else { return XCTFail("Changed depth error: \($0)") }
                        XCTAssertEqual(message, "Missing bounded fence body state")
                    }
                }
            }
        }
    }

    /// Fixed geometry checks child order, translations, group flags and an opaque nested fence.
    func testFixedChangedOrderGroupBoundaryAndOpaqueFence() throws {
        try withWorker { worker, origin in
            let root = NodeID(rawValue: 731), row = NodeID(rawValue: 83)
            let left = NodeID(rawValue: 901), right = NodeID(rawValue: 313), missing = NodeID(rawValue: 1997)
            var nodes: [NodeID: NotationNode] = [
                root: .init(id: root, kind: .group(row), origin: origin),
                row: .init(id: row, kind: .row([left, right]), origin: origin),
                left: .init(id: left, kind: .atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin),
                right: .init(id: right, kind: .atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin)
            ]
            let styles = Dictionary(uniqueKeysWithValues: nodes.keys.map { ($0, Style(level: 1, cramped: false)) })
            var original = Box(); original.width = 99
            let boxes = Dictionary(uniqueKeysWithValues: nodes.keys.map { ($0, original) })
            var a = Box(); a.width = 3; a.height = 2; a.depth = 1; a.isSymbol = true
            a.primitives = [.rule(0, 0, 3, 1, left)]
            var b = Box(); b.width = 7; b.height = 5; b.depth = 2; b.isSymbol = true
            b.primitives = [.rule(0, 0, 7, 1, right)]
            let result = try worker.rebuildFenceBody(root, replacements: [left: a, right: b], nodes: nodes, styles: styles, boxes: boxes)
            XCTAssertTrue(result.changed)
            XCTAssertEqual(result.box.width, 10); XCTAssertEqual(result.box.height, 5); XCTAssertEqual(result.box.depth, 2)
            XCTAssertEqual(result.box.atom, .ordinary); XCTAssertNil(result.box.fragments)
            XCTAssertEqual(result.box.italic, 0); XCTAssertFalse(result.box.isSymbol); XCTAssertFalse(result.box.isClasslessMiddle)
            XCTAssertEqual(result.box.localStyle?.level, 1)
            XCTAssertEqual(result.box.primitives.count, 2)
            guard case .rule(let x0, _, let w0, _, let n0) = result.box.primitives[0],
                  case .rule(let x1, _, let w1, _, let n1) = result.box.primitives[1] else { return XCTFail("Changed primitive family") }
            XCTAssertEqual([x0, w0, x1, w1], [0, 3, 3, 7]); XCTAssertEqual([n0, n1], [left, right])
            nodes[root] = .init(id: root, kind: .row([missing]), origin: origin,
                fenceIntent: .init(left: missing, body: missing, right: missing))
            let opaque = try worker.rebuildFenceBody(root, replacements: [missing: a], nodes: nodes, styles: styles, boxes: boxes)
            XCTAssertFalse(opaque.changed); XCTAssertEqual(opaque.box.width, 99)
        }
    }

    func testFixedLeftChildBoundaryErrorPrecedesMissingRightSibling() throws {
        try withWorker { worker, origin in
            let root = NodeID(rawValue: 411), fraction = NodeID(rawValue: 113)
            let numerator = NodeID(rawValue: 887), denominator = NodeID(rawValue: 59), missing = NodeID(rawValue: 1901)
            let nodes: [NodeID: NotationNode] = [
                root: .init(id: root, kind: .row([fraction, missing]), origin: origin),
                fraction: .init(id: fraction, kind: .fraction(numerator: numerator, denominator: denominator, style: .inherited, bar: true), origin: origin),
                numerator: .init(id: numerator, kind: .row([]), origin: origin),
                denominator: .init(id: denominator, kind: .row([]), origin: origin)
            ]
            let styles = Dictionary(uniqueKeysWithValues: nodes.keys.map { ($0, Style(level: 1, cramped: false)) })
            let boxes = Dictionary(uniqueKeysWithValues: nodes.keys.map { ($0, Box()) })
            XCTAssertThrowsError(try worker.rebuildFenceBody(root, replacements: [numerator: Box()], nodes: nodes, styles: styles, boxes: boxes)) {
                guard let failure = $0 as? Unsupported else { return XCTFail("Right sibling won over left: \($0)") }
                XCTAssertEqual(failure.message, "Participating middle crosses a nontransparent sizing boundary")
                XCTAssertEqual(failure.spans, origin.spans)
            }
        }
    }

    /// New actual B source/provider/layout checks; E separately replays the exact frozen six worker jobs.
    func testActualBDeepFractionFencesKeepOriginalOwnershipAndFiniteGeometry() throws {
        let registry = try RegistrySnapshot.featuresPrimaryDotless(), provider = try owner(registry)
        defer { try? provider.close() }
        let thread = pthread_self()
        for depth in [16, 24] {
            var body = "x"
            for _ in 0..<depth { body = "\\frac{" + body + "}{x}" }
            for mode in [MathMode.inline, .display] {
                let document = try compile("\\left(" + body + "\\right)", registry: registry, mode: mode,
                    key: "C21.fence-rebuild.depth\(depth)")
                let original = try InspectionEncoding.encode(document)
                for size in [20.0, 40.0] {
                    let request = try LayoutRequest(notation: document, profile: provider.context.layoutProfile,
                        nominalSize: DrawingPoints(size), resources: provider.closure)
                    guard case .prepared = try provider.prepare(.init(profile: request.profile, resources: request.resources)),
                          case .laidOut(let result) = try KaTeXLayout(metrics: provider.metrics).layout(request) else {
                        return XCTFail("Actual deep fence source unavailable")
                    }
                    XCTAssertEqual(result.request, request); XCTAssertEqual(try InspectionEncoding.encode(document), original)
                    XCTAssertEqual(Set(result.displayList.knownNodes), Set(document.draft.nodes.map(\.id)))
                    let rules = result.displayList.operations.compactMap { op -> MathRect? in
                        if case .fillRule(let rect, _) = op { return rect }; return nil
                    }
                    XCTAssertEqual(rules.count, depth)
                    XCTAssertTrue(rules.allSatisfy { $0.width.value > 0 && $0.height.value > 0 })
                    XCTAssertTrue(result.displayList.metrics.advance.value.isFinite)
                    XCTAssertTrue(result.displayList.metrics.ascent.value.isFinite)
                    XCTAssertTrue(result.displayList.metrics.descent.value.isFinite)
                }
            }
        }
        XCTAssertNotEqual(pthread_equal(thread, pthread_self()), 0)
    }
}
