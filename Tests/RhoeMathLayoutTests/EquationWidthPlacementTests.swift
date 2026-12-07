import XCTest
@testable import RhoeMathLayout

final class EquationWidthPlacementTests: XCTestCase {
    func testCenteredBodyAndInkAwareEdges() throws {
        let body = EquationWidthPlacement.Extent(width:40, minX:-1, maxX:42)
        let labels = [EquationWidthPlacement.Extent(width:12, minX:-2, maxX:13)]
        let right = try EquationWidthPlacement.plan(width:200, body:body, labels:labels, left:false, gap:10)
        XCTAssertEqual(right.bodyX, 80); XCTAssertEqual(right.labelsX, [187])
        let left = try EquationWidthPlacement.plan(width:200, body:body, labels:labels, left:true, gap:10)
        XCTAssertEqual(left.bodyX, 80); XCTAssertEqual(left.labelsX, [2])
        XCTAssertThrowsError(try EquationWidthPlacement.plan(width:60, body:body, labels:labels, left:false, gap:10))
    }
}
