import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
@testable import SwiftMathLayout

/// Portable endpoint publication tests. No font construction or native drawing.
final class EmptyFractionInkBoundsTests: XCTestCase {
    private func sourceRoot() throws -> NotationNode {
        let registry = try RegistrySnapshot.featuresConvergenceDotless()
        let request = try CompileRequest(sources: .init(primary: .init(
            key: .init(documentID: "C20.ink.guard", revision: 1), text: "\\frac{}{}", profile: .katex019)),
            registry: registry.identity, mode: .display)
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request) else {
            throw ContractError.invalid("C20 endpoint test source did not compile")
        }
        return try XCTUnwrap(doc.draft.nodes.first { $0.id == doc.draft.root })
    }

    func testDirectedExtentAtBinaryHalfwayScalesAndExactAxisPreservation() throws {
        let node = try sourceRoot()
        for exponent in [-1074, -1023, -1022, -100, -1, 0, 52, 500, 1021] {
            let scale = Double(sign: .plus, exponent: exponent, significand: 1)
            var box = Box()
            box.ink = Ink(minX: -scale, minY: 0.25, maxX: scale.nextUp, maxY: 0.75)
            let r = try EmptyFractionInkBounds.rect(for: box, root: node, nodes: [node.id: node])
            // Exact required span is 2*scale plus the positive successor step.
            // At normal powers that lies halfway between representable spans.
            XCTAssertEqual(r.origin.x.value, -scale)
            XCTAssertEqual(r.width.value, (2 * scale).nextUp)
            XCTAssertGreaterThanOrEqual(r.origin.x.value + r.width.value, scale.nextUp)
            XCTAssertEqual(r.origin.y.value, 0.25)
            XCTAssertEqual(r.height.value, 0.5) // already exact: no automatic padding
        }
    }

    func testBlankIsCanonicalZeroAndExactBoundsSurvivePublicEncoding() throws {
        let node = try sourceRoot()
        let blank = try EmptyFractionInkBounds.rect(for: Box(), root: node, nodes: [node.id: node])
        XCTAssertEqual(blank.origin.x.value, 0)
        XCTAssertEqual(blank.origin.y.value, 0)
        XCTAssertEqual(blank.width.value, 0)
        XCTAssertEqual(blank.height.value, 0)
        var box = Box()
        box.ink = Ink(minX: -0.5, minY: 0.25, maxX: 0.75, maxY: 1)
        let r = try EmptyFractionInkBounds.rect(for: box, root: node, nodes: [node.id: node])
        XCTAssertEqual(r.width.value, 1.25)
        XCTAssertEqual(r.height.value, 0.75)
        let decoded = try JSONDecoder().decode(MathRect.self, from: JSONEncoder().encode(r))
        XCTAssertEqual(decoded, r)
        XCTAssertEqual(decoded.origin.x.value + decoded.width.value, 0.75)
        XCTAssertEqual(decoded.origin.y.value + decoded.height.value, 1)
    }

    func testFinalRuleSumIsEnclosedBeyondRoundedDoubleEquality() throws {
        let node = try sourceRoot()
        var box = Box()
        let width = 5 * Double.ulpOfOne / 2
        // 1 + 2.5ULP rounds down to 1 + 2ULP. Exact-real containment requires
        // the next upper endpoint, even though a rounded equality check passes.
        box.primitives = [.rule(1, 0, width, 0.25, node.id)]
        box.ink = Ink(minX: 1, minY: 0, maxX: 1 + width, maxY: 0.25)
        let r = try EmptyFractionInkBounds.rect(for: box, root: node, nodes: [node.id: node])
        XCTAssertEqual(r.origin.x.value, 1)
        XCTAssertEqual(r.width.value, 3 * Double.ulpOfOne)
        XCTAssertGreaterThan(r.origin.x.value + r.width.value, 1 + width)
        XCTAssertEqual(r.height.value, 0.25)
        guard case .rule(let x, let y, let w, let h, let owner) = box.primitives[0] else {
            return XCTFail("Original rule changed")
        }
        XCTAssertEqual(x, 1); XCTAssertEqual(y, 0); XCTAssertEqual(w, width)
        XCTAssertEqual(h, 0.25); XCTAssertEqual(owner, node.id)
    }

    func testFinalTranslatedRuleIsIncludedAlongsideOriginalRootInk() throws {
        let node = try sourceRoot()
        var box = Box()
        box.ink = Ink(minX: -2, minY: -3, maxX: 2, maxY: 3)
        box.primitives = [.rule(4, 5, 0.5, 0.75, node.id)]
        let r = try EmptyFractionInkBounds.rect(for: box, root: node, nodes: [node.id: node])
        XCTAssertEqual(r.origin.x.value, -2); XCTAssertEqual(r.origin.y.value, -3)
        XCTAssertEqual(r.width.value, 6.5); XCTAssertEqual(r.height.value, 8.75)
    }

    func testInvalidAndNonrepresentableBoundsFailWithActualSourceOwner() throws {
        let node = try sourceRoot()
        func code(_ box: Box, nodes: [NodeID: NotationNode]? = nil) -> Diagnostic.Code? {
            do {
                _ = try EmptyFractionInkBounds.rect(for: box, root: node, nodes: nodes ?? [node.id: node])
                XCTFail("Expected endpoint guard refusal")
            } catch let failure as EmptyFractionGeometry.Failure {
                XCTAssertEqual(failure.spans, node.origin.spans)
                XCTAssertTrue(failure.message.contains(String(node.id.rawValue)))
                return failure.code
            } catch { XCTFail("Unexpected endpoint guard error: \(error)") }
            return nil
        }
        var box = Box()
        box.ink = Ink(minX: .nan, minY: 0, maxX: 1, maxY: 1)
        XCTAssertEqual(code(box), .invalidNotation)
        box.ink = Ink(minX: 1, minY: 0, maxX: -1, maxY: 1)
        XCTAssertEqual(code(box), .invalidNotation)
        box.ink = Ink(minX: -.greatestFiniteMagnitude, minY: 0, maxX: .greatestFiniteMagnitude, maxY: 1)
        XCTAssertEqual(code(box), .resourceExhausted)
        box.ink = nil
        box.primitives = [.rule(.greatestFiniteMagnitude, 0, .greatestFiniteMagnitude, 1, node.id)]
        XCTAssertEqual(code(box), .resourceExhausted)
        box.primitives = [.rule(1, 0, .leastNonzeroMagnitude, 1, node.id)]
        XCTAssertEqual(code(box), .resourceExhausted)
        box.primitives = [.rule(0, 0, 0, 1, node.id)]
        XCTAssertEqual(code(box), .invalidNotation)
        box.primitives = [.rule(0, 0, 1, 1, node.id)]
        XCTAssertEqual(code(box, nodes: [:]), .invalidNotation)
    }
}
