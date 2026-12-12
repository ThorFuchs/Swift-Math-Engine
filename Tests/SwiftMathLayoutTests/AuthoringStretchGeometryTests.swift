import XCTest
import SwiftMathModel
@testable import SwiftMathLayout

/// Independent fixed-box equations; no B source, font loading, Core or D drawing.
final class AuthoringStretchGeometryTests: XCTestCase {
    private func measured(width: Double = 40, gaps: [Double] = [0],
                          h: [Int] = [1, 0], v: [Int] = [0, 0],
                          hd: [Bool] = [true], vd: [Bool] = [],
                          remaining: Int = 65536, operations: Int = 65536,
                          cellPrimitives: Int = 0) throws -> TableLayoutGeometry {
        var cell = Box(); cell.width = width; cell.height = 4; cell.depth = 2
        cell.primitives = Array(repeating: .rule(0, 0, 1, 1, .init(rawValue: 7)), count: cellPrimitives)
        return try .measure([[cell]], alignmentFractions: [0.5], beforeGaps: [0], afterGaps: [0],
            strutHeight: 16.8, strutDepth: 7.2, axis: 5, rowGaps: gaps,
            horizontalRuleCounts: h, verticalRuleCounts: v, ruleThickness: 0.8,
            repeatedHorizontalSeparation: 5, repeatedVerticalSeparation: 4,
            tableNode: .init(rawValue: 99), maximumRules: AuthoringContract.maximumRuleRecords,
            maximumRulesPerBoundary: AuthoringContract.maximumRulesPerBoundary,
            horizontalDashed: hd, verticalDashed: vd, endpointDash: 8,
            remainingDecorationOperations: remaining, maximumCells: 256, maximumOperations: operations)
    }
    func testHorizontalEndpointRectanglesRetainSealedLogicalExtentAndActualOwner() throws {
        let x = try measured()
        XCTAssertEqual(x.decorationOperations, 4)
        // The top hline's thickness counts in the height, as in array.ts.
        XCTAssertEqual(x.box.width, 40); XCTAssertEqual(x.box.height, 17.8); XCTAssertEqual(x.box.depth, 7)
        let expectedX = [0.0, 28.0/3, 68.0/3, 36]
        let expectedWidth = [4.0, 8, 8, 4]
        for (i, op) in x.box.primitives.enumerated() {
            guard case .rule(let px, let py, let w, let h, let id) = op else { return XCTFail("Generic rectangle required") }
            XCTAssertEqual(px, expectedX[i], accuracy: 1e-12); XCTAssertEqual(py, 17)
            XCTAssertEqual(w, expectedWidth[i]); XCTAssertEqual(h, 0.8); XCTAssertEqual(id.rawValue, 99)
        }
        XCTAssertEqual(x.box.ink?.maxY, 17.8)
    }
    func testVerticalEndpointRectanglesAndMixedRepetitionsKeepOrientationAndPhase() throws {
        let x = try measured(h: [2,0], v: [2,0], hd: [false,true], vd: [true,false])
        XCTAssertEqual(x.box.width, 44); XCTAssertEqual(x.box.height, 20.3); XCTAssertEqual(x.box.depth, 9.5)
        XCTAssertEqual(x.decorationOperations, 9) // H solid1+dash4, V dash3+solid1.
        guard case .rule(let px, let py, let w, let h, _) = x.box.primitives[5] else { return XCTFail("Vertical first half") }
        XCTAssertEqual(px, -0.4); XCTAssertEqual(py, -9.5); XCTAssertEqual(w, 0.8); XCTAssertEqual(h, 4)
        guard case .rule(_, let terminalY, _, let terminalH, _) = x.box.primitives[7] else { return XCTFail("Vertical terminal half") }
        XCTAssertEqual(terminalY + terminalH, 19.5)
    }
    func testWholeTableAndRemainingRequestCapsIncludeSolidsAndActualChildCosts() throws {
        let limit = try measured(width: 16 * 4094, h: [8,0], hd: [true,true,true,true,false,false,false,false])
        XCTAssertEqual(limit.decorationOperations, 16384)
        XCTAssertThrowsError(try measured(width: 16 * 4094, h: [8,0], hd: [true,true,true,true,true,false,false,false]))
        XCTAssertThrowsError(try measured(remaining: 3))
        XCTAssertThrowsError(try measured(operations: 5, cellPrimitives: 2))
        XCTAssertEqual(try measured(operations: 6, cellPrimitives: 2).box.primitives.count, 6)
    }
    func testRequestDebitSpansSiblingTablesWithoutDoubleChargingChildWork() throws {
        var budget = TableDecorationBudget(drawOperations: 100000)
        for _ in 0..<4 { try budget.charge(16384) }
        XCTAssertEqual(budget.used, 65536); XCTAssertEqual(budget.remaining, 0)
        XCTAssertThrowsError(try budget.charge(1)); XCTAssertEqual(budget.used, 65536)
        var small = TableDecorationBudget(drawOperations: 5)
        try small.charge(4); XCTAssertEqual(small.remaining, 1)
        XCTAssertThrowsError(try small.charge(2)); XCTAssertEqual(small.used, 4)
    }
    func testSignedTerminalResidualPreservesStrutExtentAndRejectsNegativeLogicalTotal() throws {
        let x = try measured(gaps: [-8], h: [0,0], hd: [])
        XCTAssertEqual(x.rowResidualGaps, [-8]); XCTAssertEqual(x.rowDepths, [7.2])
        XCTAssertEqual(x.rowBaselines[0], -3.8, accuracy: 1e-12)
        XCTAssertEqual(x.box.height, 13, accuracy: 1e-12); XCTAssertEqual(x.box.depth, 11, accuracy: 1e-12)
        XCTAssertThrowsError(try measured(gaps: [-25], h: [0,0], hd: []))
    }
}
