import XCTest
import SwiftMathModel
import SwiftMathFontData
@testable import SwiftMathLayout

/// Fixed numerical inputs, not B source/Core/native/font/preparation evidence.
/// Prepared source only until the supported host slot is granted.
final class AuthoringGeometryTests: XCTestCase {
    private func cell(_ width: Double = 10, height: Double = 4, depth: Double = 2) -> Box {
        var box = Box(); box.width = width; box.height = height; box.depth = depth
        box.ink = .init(minX: 0, minY: -depth, maxX: width, maxY: height)
        return box
    }
    private func measure(_ rows: [[Box]], gaps: [Double] = [], jot: Double = 0,
                         horizontal: [Int] = [], vertical: [Int] = [],
                         before: [Double] = [0], after: [Double] = [0],
                         ops: Int = 128, maxRules: Int = 64, perBoundary: Int = 8) throws -> TableLayoutGeometry {
        try .measure(rows, alignmentFractions: Array(repeating: 0.5, count: before.count),
                     beforeGaps: before, afterGaps: after,
                     strutHeight: 16.8, strutDepth: 7.2, axis: 5, interRowDepth: jot,
                     rowGaps: gaps, horizontalRuleCounts: horizontal, verticalRuleCounts: vertical,
                     ruleThickness: 0.8, repeatedHorizontalSeparation: 5, repeatedVerticalSeparation: 4,
                     tableNode: .init(rawValue: 83), maximumRules: maxRules,
                     maximumRulesPerBoundary: perBoundary, maximumCells: 256, maximumOperations: ops)
    }

    func testSizingFollowsKaTeXSizeStyleMapAndMetricSets() throws {
        let text = Style(level: 1, cramped: false)
        // \Huge: script 10 (2.074), scriptscript 9 (1.728); both keep text metrics.
        let huge = text.sized(.Huge)
        XCTAssertEqual(huge.multiplier, 2.488)
        XCTAssertEqual(huge.sup.multiplier, 2.074)
        XCTAssertEqual(huge.sup.sup.multiplier, 1.728)
        XCTAssertEqual(huge.sup.parameters.sup1, 0.413)
        // \tiny: every style is size 1 with scriptscript metrics.
        let tiny = text.sized(.tiny)
        XCTAssertEqual(tiny.multiplier, 0.5)
        XCTAssertEqual(tiny.sup.multiplier, 0.5)
        XCTAssertEqual(tiny.parameters.quad, 1.472)
        // havingSize lifts script styles to text and keeps display and cramping.
        XCTAssertEqual(text.sup.sized(.large).level, 1)
        XCTAssertEqual(text.explicit(.display).sized(.large).level, 0)
        XCTAssertTrue(text.sub.sized(.large).cramped)
        // A style switch keeps the size.
        XCTAssertEqual(huge.explicit(.scriptScript).multiplier, 1.728)
        // units.ts: em is the text quad at the current size, absolute pt is not scaled.
        XCTAssertEqual(try ExplicitSpaceGeometry.textEm(1, nominal: 20, style: huge.sup), 2.488 * 20, accuracy: 1e-12)
        XCTAssertEqual(try ExplicitSpaceGeometry.textEm(1, nominal: 20, style: tiny), 1.472 * 0.5 * 20, accuracy: 1e-12)
        XCTAssertEqual(try ExplicitSpaceGeometry.texPoints(10, nominal: 20), 20)
    }

    func testMuUsesCurrentScriptQuadWhileFixedEmUsesTextOptions() throws {
        let expected = [10.0 / 3, 2.7323333333333335, 2.453333333333333]
        for (i, style) in [MathStyle.text, .script, .scriptScript].enumerated() {
            let s = Style(level: 1, cramped: false).explicit(style)
            XCTAssertEqual(try ExplicitSpaceGeometry.mu(3, nominal: 20, style: s), expected[i], accuracy: 1e-12)
            XCTAssertEqual(try ExplicitSpaceGeometry.textEm(1, nominal: 20, style: s), 20)
            XCTAssertEqual(try ExplicitSpaceGeometry.textEm(0.5, nominal: 20, style: s), 10)
            XCTAssertEqual(try ExplicitSpaceGeometry.textEm(2, nominal: 20, style: s), 40)
        }
        XCTAssertEqual(try ExplicitSpaceGeometry.mu(4, nominal: 20, style: Style(level: 1, cramped: false).explicit(.script)),
                       3.643111111111111, accuracy: 1e-12)
        XCTAssertEqual(try ExplicitSpaceGeometry.mu(5, nominal: 20, style: Style(level: 1, cramped: false).explicit(.scriptScript)),
                       4.088888888888889, accuracy: 1e-12)
    }

    func testPtExZeroAndSignedNumericalConversionsAreFiniteWithoutClamping() throws {
        XCTAssertEqual(try ExplicitSpaceGeometry.texPoints(2, nominal: 20), 4)
        XCTAssertEqual(try ExplicitSpaceGeometry.textEx(0.5, nominal: 20, style: Style(level: 1, cramped: false)), 4.31, accuracy: 1e-12)
        XCTAssertEqual(try ExplicitSpaceGeometry.mu(0, nominal: 20, style: Style(level: 1, cramped: false).explicit(.script)), 0)
        XCTAssertEqual(try ExplicitSpaceGeometry.mu(-3, nominal: 20, style: Style(level: 1, cramped: false).explicit(.text)), -10.0 / 3, accuracy: 1e-12)
        XCTAssertThrowsError(try ExplicitSpaceGeometry.textEm(.infinity, nominal: 20, style: Style(level: 1, cramped: false)))
        XCTAssertThrowsError(try ExplicitSpaceGeometry.textEm(1, nominal: 0, style: Style(level: 1, cramped: false)))
        XCTAssertThrowsError(try ExplicitSpaceGeometry.textEm(.greatestFiniteMagnitude, nominal: 40, style: Style(level: 1, cramped: false)))
    }

    func testArrayRuleMetricIsDistinctFromScriptFractionThickness() {
        for style in [MathStyle.text, .script, .scriptScript] {
            let p = KaTeXParameters(style: style)
            XCTAssertEqual(p.arrayRuleWidth, 0.04); XCTAssertEqual(p.doubleRuleSep, 0.2)
            XCTAssertEqual(p.ptPerEm, 10)
        }
        XCTAssertEqual(KaTeXParameters(style: .script).rule, 0.049)
    }

    func testPositiveDistanceIsAbsorbedByDeepCellInsteadOfAddedToIt() throws {
        let g = try measure([[cell(depth: 30)]], gaps: [8])
        let control = try measure([[cell(depth: 30)]])
        XCTAssertEqual(g.rowDepths, [30]); XCTAssertEqual(g.rowResidualGaps, [0])
        XCTAssertEqual(g.rowBaselines, control.rowBaselines)
        XCTAssertEqual(g.box.height, control.box.height); XCTAssertEqual(g.box.depth, control.box.depth)
    }

    func testPositiveTerminalDistancePersistsAndJotFollowsAbsorption() throws {
        let g = try measure([[cell()], [cell()]], gaps: [4, 10], jot: 6)
        XCTAssertEqual(g.rowDepths[0], 17.2, accuracy: 1e-12)
        XCTAssertEqual(g.rowDepths[1], 17.2, accuracy: 1e-12)
        XCTAssertEqual(g.rowResidualGaps, [0, 0])
        XCTAssertEqual(g.box.height, 39, accuracy: 1e-12)
        XCTAssertEqual(g.rowBaselines[0], 22.2, accuracy: 1e-12)
        XCTAssertEqual(g.rowBaselines[1], -11.8, accuracy: 1e-12)
    }

    func testNegativeResidualMovesFollowingBaselineWithoutChangingRowDepth() throws {
        let g = try measure([[cell()], [cell()]], gaps: [-5, -3])
        XCTAssertEqual(g.rowDepths, [7.2, 7.2]); XCTAssertEqual(g.rowResidualGaps, [-5, -3])
        XCTAssertEqual(g.rowBaselines[0], 8.2, accuracy: 1e-12)
        XCTAssertEqual(g.rowBaselines[1], -10.8, accuracy: 1e-12)
        XCTAssertEqual(g.box.depth, 18, accuracy: 1e-12) // Final row strut remains real.
        XCTAssertThrowsError(try measure([[cell()]], gaps: [-25]))
    }

    func testLeadingInteriorAndTerminalHorizontalRulesUseActualBoundaryBaselines() throws {
        let g = try measure([[cell()], [cell()]], horizontal: [1, 1, 1])
        var ys: [Double] = []
        for op in g.box.primitives {
            guard case .rule(let x, let y, let w, let h, let owner) = op else { return XCTFail("Expected rectangle") }
            XCTAssertEqual(x, 0); XCTAssertEqual(w, 10); XCTAssertEqual(h, 0.8)
            XCTAssertEqual(owner.rawValue, 83); ys.append(y)
        }
        XCTAssertEqual(ys, [29, 5, -19])
        // array.ts: an hline is a vlist child, so the top rule's thickness counts.
        XCTAssertEqual(g.box.height, 29.8, accuracy: 1e-12); XCTAssertEqual(g.box.depth, 19)
        XCTAssertEqual(g.box.ink?.maxY ?? 0, 29.8, accuracy: 1e-12)
    }

    func testRepeatedHorizontalRulePositionSeparationShiftsRowsButNotThickness() throws {
        let g = try measure([[cell()]], horizontal: [2, 2])
        XCTAssertEqual(g.rowBaselines[0], 0.2, accuracy: 1e-12)
        var ys: [Double] = []
        for p in g.box.primitives { if case .rule(_, let y, _, let h, _) = p { ys.append(y); XCTAssertEqual(h, 0.8) } }
        XCTAssertEqual(ys, [22, 17, -7, -12])
        XCTAssertEqual(g.box.height, 22.8, accuracy: 1e-12)
        XCTAssertEqual(g.box.ink?.maxY ?? 0, 22.8, accuracy: 1e-12)
    }

    func testSingleVerticalRulesHaveZeroAdvanceAndHalfThicknessExteriorInk() throws {
        let control = try measure([[cell()]], before: [10], after: [10])
        let g = try measure([[cell()]], vertical: [1, 1], before: [10], after: [10])
        XCTAssertEqual(g.box.width, control.box.width); XCTAssertEqual(g.columnOrigins, [10])
        XCTAssertEqual(g.box.ink?.minX ?? 0, -0.4, accuracy: 1e-12)
        XCTAssertEqual(g.box.ink?.maxX ?? 0, 30.4, accuracy: 1e-12)
        var xs: [Double] = []
        for p in g.box.primitives {
            if case .rule(let x, let y, let w, let h, _) = p {
                xs.append(x); XCTAssertEqual(y, -7, accuracy: 1e-12); XCTAssertEqual(w, 0.8); XCTAssertEqual(h, 24)
            }
        }
        XCTAssertEqual(xs, [-0.4, 29.6])
    }

    func testRepeatedInteriorSeparatorsConsumeOnlyTheirCenterSeparation() throws {
        let g = try measure([[cell(10), cell(20)]], vertical: [1, 2, 1], before: [10, 10], after: [10, 10])
        XCTAssertEqual(g.columnOrigins, [10, 44]); XCTAssertEqual(g.box.width, 74)
        var xs: [Double] = []
        for p in g.box.primitives { if case .rule(let x, _, _, _, _) = p { xs.append(x) } }
        XCTAssertEqual(xs, [-0.4, 29.6, 33.6, 73.6])
    }

    func testCrossingRulesStayGenericAndZeroExtentDoesNotDisappear() throws {
        let g = try measure([[cell()]], horizontal: [1, 1], vertical: [1, 1])
        XCTAssertEqual(g.box.primitives.count, 4)
        XCTAssertEqual(g.box.ink?.minX ?? 0, -0.4, accuracy: 1e-12)
        XCTAssertEqual(g.box.ink?.maxX ?? 0, 10.4, accuracy: 1e-12)
        XCTAssertThrowsError(try measure([[cell(0)]], horizontal: [1, 0])) { error in
            guard let unavailable = error as? TableLayoutGeometry.Unavailable,
                  case .zeroRuleExtent = unavailable else { return XCTFail("Wrong zero-rule disposition") }
        }
        XCTAssertThrowsError(try measure([], horizontal: [1], before: [], after: []))
    }

    func testRulesAndCellsShareOneBudgetAndMalformedCountsRejectBeforeEmission() throws {
        var b = cell(); b.primitives = [.rule(0, 0, 1, 1, .init(rawValue: 7))]
        XCTAssertThrowsError(try measure([[b]], horizontal: [1, 1], ops: 2))
        XCTAssertThrowsError(try measure([[cell()]], horizontal: [9, 0]))
        XCTAssertThrowsError(try measure([[cell()]], horizontal: [2, 0], maxRules: 1))
        XCTAssertThrowsError(try measure([[cell()]], horizontal: [-1, 0]))
        XCTAssertThrowsError(try measure([[cell()]], gaps: [.nan]))
        XCTAssertThrowsError(try measure([[cell()]], gaps: [0, 0]))
        XCTAssertThrowsError(try measure([[cell()]], vertical: [1, 0, 0]))
    }

    func testDashPlanChecksCountBeforeIntOrAllocationAndClipsLastRectangle() throws {
        let plan = try RuleDashGeometry.plan(extent: 17, dash: 3, gap: 3, maximumOperations: 3)
        XCTAssertEqual(plan.count, 3)
        XCTAssertEqual(try plan.segment(0).start, 0); XCTAssertEqual(try plan.segment(2).start, 12)
        XCTAssertEqual(try plan.segment(2).length, 3)
        let clipped = try RuleDashGeometry.plan(extent: 14, dash: 3, gap: 3, maximumOperations: 3)
        XCTAssertEqual(try clipped.segment(2).length, 2)
        XCTAssertThrowsError(try RuleDashGeometry.plan(extent: 19, dash: 3, gap: 3, maximumOperations: 3))
        XCTAssertThrowsError(try RuleDashGeometry.plan(extent: 1e200, dash: 1e-200, gap: 1e-200, maximumOperations: 65536))
        XCTAssertThrowsError(try RuleDashGeometry.plan(extent: .infinity, dash: 1, gap: 1, maximumOperations: 1))
        XCTAssertThrowsError(try RuleDashGeometry.plan(extent: 1, dash: 0, gap: 1, maximumOperations: 1))
        XCTAssertThrowsError(try plan.segment(3))
        XCTAssertEqual(try RuleDashGeometry.plan(extent: 0, dash: 1, gap: 1, maximumOperations: 0).count, 0)
    }
}

final class RadicalVinculumTests: XCTestCase {
    /// The parsed svgGeometry.ts surds are the stored paths, each point moved
    /// by at most the extra vinculum (here one unit at an em of 1000).
    func testThickenedSurdsFollowTheStoredPaths() throws {
        func points(_ elements: [PathElement]) -> [(Double, Double)] {
            elements.flatMap { element -> [(Double, Double)] in
                switch element {
                case .move(let p), .line(let p): [(p.x.value, p.y.value)]
                case .cubic(let a, let b, let c): [(a.x.value, a.y.value), (b.x.value, b.y.value), (c.x.value, c.y.value)]
                default: []
                }
            }
        }
        for shape in 0..<5 {
            let stored = points(try RadicalGeometry.path(shape: shape, width: 400, em: 1000, x: 0, top: 0))
            let parsed = points(try RadicalGeometry.path(shape: shape, width: 400, em: 1000, x: 0, top: 0, extra: 0.001))
            XCTAssertEqual(parsed.count, stored.count, "shape \(shape)")
            for (a, b) in zip(stored, parsed) {
                XCTAssertLessThanOrEqual(abs(a.0 - b.0), 1.01, "shape \(shape)")
                XCTAssertLessThanOrEqual(abs(a.1 - b.1), 1.01, "shape \(shape)")
            }
        }
    }
}
