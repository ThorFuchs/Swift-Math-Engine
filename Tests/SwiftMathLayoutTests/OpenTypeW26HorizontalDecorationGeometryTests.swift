import XCTest
import SwiftMathModel
@testable import SwiftMathLayout

final class OpenTypeW26HorizontalDecorationGeometryTests: XCTestCase {
    func testActualMarkInkClearsBothSidesWhileConstructionOwnsAdvance() throws {
        let body = try OpenTypeStructuralExtent(advance:10,bottom:-2,top:6)
        let above = try OpenTypeHorizontalDecorationGeometry.plan(body:body,markExtent:16,markBottom:1,markTop:4,gap:2,placement:.above)
        XCTAssertEqual(above.advance,16); XCTAssertEqual(above.bodyX,3); XCTAssertEqual(above.markX,0)
        XCTAssertEqual(above.baseline,7); XCTAssertEqual(above.logicalBottom,-2); XCTAssertEqual(above.logicalTop,11)
        let below = try OpenTypeHorizontalDecorationGeometry.plan(body:body,markExtent:16,markBottom:1,markTop:4,gap:2,placement:.below)
        XCTAssertEqual(below.baseline,-8); XCTAssertEqual(below.logicalBottom,-7); XCTAssertEqual(below.logicalTop,6)
    }

    func testEmptyInkBodyRetainsPhysicalAdvanceAndInvalidInkDoesNotMakeAZeroRule() throws {
        let body = try OpenTypeStructuralExtent(advance:0,bottom:0,top:0)
        let plan = try OpenTypeHorizontalDecorationGeometry.plan(body:body,markExtent:12,markBottom:-2,markTop:3,gap:1,placement:.above)
        XCTAssertEqual(plan.advance,12); XCTAssertEqual(plan.bodyX,6); XCTAssertEqual(plan.baseline,3)
        XCTAssertEqual(plan.logicalTop,6)
        XCTAssertThrowsError(try OpenTypeHorizontalDecorationGeometry.plan(body:body,markExtent:12,markBottom:0,markTop:0,gap:1,placement:.above))
        XCTAssertThrowsError(try OpenTypeHorizontalDecorationGeometry.plan(body:body,markExtent:.infinity,markBottom:0,markTop:2,gap:1,placement:.above))
    }
}
