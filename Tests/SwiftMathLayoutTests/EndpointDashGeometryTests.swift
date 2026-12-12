import XCTest
import SwiftMathModel
@testable import SwiftMathLayout

/// Registered source controls for the actual E14 endpoint policy; execution recorded separately.
final class EndpointDashGeometryTests: XCTestCase {
    func testShortSpanHasOneDeclaredFullSpanRectangle() throws {
        for length in [2.0, 8.0] {
            let p = try EndpointDashGeometry.plan(extent: length, targetDash: 8, maximumOperations: 1)
            XCTAssertEqual(p.count, 1); XCTAssertEqual(p.gaps, 0)
            XCTAssertEqual(try p.segment(0).start, 0); XCTAssertEqual(try p.segment(0).length, length)
        }
    }
    func testEndpointHalvesInteriorDashAndAdjustedGapsCoverDeclaredSpan() throws {
        let p = try EndpointDashGeometry.plan(extent: 40, targetDash: 8, maximumOperations: 4)
        XCTAssertEqual(p.gaps, 3); XCTAssertEqual(p.count, 4)
        XCTAssertEqual(p.actualGap, 16.0 / 3, accuracy: 1e-12)
        let segments = try (0..<p.count).map { try p.segment($0) }
        XCTAssertEqual(segments.first?.start, 0)
        XCTAssertEqual(segments[0].length, 4); XCTAssertEqual(segments[1].length, 8)
        XCTAssertEqual(segments[2].length, 8); XCTAssertEqual(segments[3].length, 4)
        XCTAssertEqual(segments[3].start + segments[3].length, 40)
        for i in 1..<segments.count {
            XCTAssertEqual(segments[i].start - segments[i-1].start - segments[i-1].length, 16.0 / 3, accuracy: 1e-12)
        }
    }
    func testRoundingTransitionsAreExplicitAndRemainEndpointBounded() throws {
        for (length, gaps) in [(24.0.nextDown, 1), (24.0, 2), (24.0.nextUp, 2),
                               (40.0.nextDown, 2), (40.0, 3), (40.0.nextUp, 3)] {
            let p = try EndpointDashGeometry.plan(extent: length, targetDash: 8, maximumOperations: 8)
            XCTAssertEqual(p.gaps, gaps)
            for i in 0..<p.count {
                let s = try p.segment(i); XCTAssertGreaterThan(s.length, 0)
                XCTAssertGreaterThanOrEqual(s.start, 0); XCTAssertLessThanOrEqual(s.start + s.length, length)
            }
        }
    }
    func testAllLinesShareOneRemainingBudgetBeforeSegmentEmission() throws {
        let p = try EndpointDashGeometry.preflight([40, 40], targetDash: 8, maximumStrokes: 2, remainingOperations: 8)
        XCTAssertEqual(p.map(\.count), [4, 4])
        XCTAssertThrowsError(try EndpointDashGeometry.preflight([40, 40], targetDash: 8, maximumStrokes: 2, remainingOperations: 7))
        XCTAssertThrowsError(try EndpointDashGeometry.preflight([40, 40], targetDash: 8, maximumStrokes: 1, remainingOperations: 8))
        XCTAssertThrowsError(try EndpointDashGeometry.plan(extent: 40, targetDash: 8, maximumOperations: 3))
    }
    func testNonfiniteZeroAndExtremeWorkRejectBeforeIntOrSegmentLoop() throws {
        for length in [0.0, -1, .infinity, .nan] {
            XCTAssertThrowsError(try EndpointDashGeometry.plan(extent: length, targetDash: 8, maximumOperations: 65536))
        }
        XCTAssertThrowsError(try EndpointDashGeometry.plan(extent: 1e200, targetDash: 1e-200, maximumOperations: 65536))
        XCTAssertThrowsError(try EndpointDashGeometry.plan(extent: 1, targetDash: 0, maximumOperations: 1))
        XCTAssertThrowsError(try EndpointDashGeometry.plan(extent: 1, targetDash: 8, maximumOperations: 0))
    }
    func testFourTeXPointRecipeIsFixedWhileScriptRuleThicknessScales() throws {
        XCTAssertEqual(try ExplicitSpaceGeometry.texPoints(4, nominal: 20), 8)
        XCTAssertEqual(try ExplicitSpaceGeometry.texPoints(4, nominal: 40), 16)
        XCTAssertEqual(0.04 * 0.7 * 20, 0.56, accuracy: 1e-12)
        XCTAssertEqual(0.04 * 0.5 * 20, 0.4, accuracy: 1e-12)
    }
    func testPerRuleLimitPrecedesLargerRequestAllowance() throws {
        let p = try EndpointDashGeometry.plan(extent: 16 * 4095, targetDash: 8, maximumOperations: 65536)
        XCTAssertEqual(p.count, 4096)
        XCTAssertThrowsError(try EndpointDashGeometry.plan(extent: 16 * 4096, targetDash: 8, maximumOperations: 65536))
    }
    func testTableDecorationLimitIncludesSolidRectanglesAndRepeatedCopies() throws {
        let lengths = Array(repeating: 16.0 * 4094, count: 4)
        let p = try EndpointDashGeometry.preflight(lengths, targetDash: 8, maximumStrokes: 8,
            remainingOperations: 65536, solidRectangles: 4)
        XCTAssertEqual(p.reduce(4) { $0 + $1.count }, 16384)
        XCTAssertThrowsError(try EndpointDashGeometry.preflight(lengths, targetDash: 8, maximumStrokes: 9,
            remainingOperations: 65536, solidRectangles: 5))
        XCTAssertThrowsError(try EndpointDashGeometry.preflight(lengths, targetDash: 8, maximumStrokes: 8,
            remainingOperations: 16383, solidRectangles: 4))
    }
}
