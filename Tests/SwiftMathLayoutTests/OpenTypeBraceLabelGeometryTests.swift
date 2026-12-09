import XCTest
@testable import SwiftMathLayout
import SwiftMathModel

final class OpenTypeBraceLabelGeometryTests: XCTestCase {
    func testAboveAndBelowKeepThePinnedGapAndBaseWidth() throws {
        let base = try OpenTypeStructuralExtent(advance: 20, bottom: -4, top: 8)
        let label = try OpenTypeStructuralExtent(advance: 8, bottom: -2, top: 5)
        let upper = try OpenTypeBraceLabelGeometry.plan(base: base, label: label, placement: .above, size: .init(10))
        XCTAssertEqual(upper.advance, 20); XCTAssertEqual(upper.baseX, 0); XCTAssertEqual(upper.labelX, 6)
        XCTAssertEqual(upper.labelBaseline + label.bottom - base.top, 2, accuracy: 1e-12)
        let lower = try OpenTypeBraceLabelGeometry.plan(base: base, label: label, placement: .below, size: .init(10))
        XCTAssertEqual(base.bottom - (lower.labelBaseline + label.top), 2, accuracy: 1e-12)
        XCTAssertLessThan(lower.logicalBottom, base.bottom)
    }
    func testWideLabelExpandsContainerWithoutStretchingBase() throws {
        let base = try OpenTypeStructuralExtent(advance: 10, bottom: -3, top: 7)
        let label = try OpenTypeStructuralExtent(advance: 24, bottom: -2, top: 5)
        let plan = try OpenTypeBraceLabelGeometry.plan(base: base, label: label, placement: .above, size: .init(20))
        XCTAssertEqual(plan.advance, 24); XCTAssertEqual(plan.baseX, 7); XCTAssertEqual(plan.labelX, 0)
        XCTAssertEqual(plan.labelBaseline + label.bottom - base.top, 4, accuracy: 1e-12)
    }
    func testEmptyLabelAndInvalidSizeAreBounded() throws {
        let base = try OpenTypeStructuralExtent(advance: 0, bottom: 0, top: 0)
        let plan = try OpenTypeBraceLabelGeometry.plan(base: base, label: base, placement: .above, size: .init(10))
        XCTAssertEqual(plan.advance, 0); XCTAssertEqual(plan.logicalTop, 2)
        XCTAssertThrowsError(try OpenTypeBraceLabelGeometry.plan(base: base, label: base, placement: .above, size: .init(0)))
    }
}
