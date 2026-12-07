import XCTest
import RhoeMathModel
@testable import RhoeMathLayout

final class EnclosureGeometryTests: XCTestCase {
    func testPinnedCancellationViewportAndLogicalOverhang() throws {
        let single = try EnclosureGeometry.marks(.cancel, width: 10, height: 8, depth: 2, em: 20, xHeight: 8.62, character: true)
        XCTAssertEqual(single.count, 1)
        let a = try XCTUnwrap(single.first)
        XCTAssertEqual(a.ink.minX, 0, accuracy: 1e-12); XCTAssertEqual(a.ink.maxX, 10, accuracy: 1e-12)
        XCTAssertEqual(a.ink.minY, -6, accuracy: 1e-12); XCTAssertEqual(a.ink.maxY, 12, accuracy: 1e-12)
        // Distance to the center line remains half the pinned 0.046em stroke.
        let distances = a.vertices.map { abs(18 * $0.x - 10 * ($0.y + 6)) / hypot(10, 18) }
        XCTAssertEqual(try XCTUnwrap(distances.max()), 0.46, accuracy: 1e-12)
        let composite = try EnclosureGeometry.marks(.xcancel, width: 10, height: 8, depth: 2, em: 20, xHeight: 8.62, character: false)
        XCTAssertEqual(composite.count, 2)
        for mark in composite {
            XCTAssertEqual(mark.ink.minX, -4, accuracy: 1e-12); XCTAssertEqual(mark.ink.maxX, 14, accuracy: 1e-12)
            XCTAssertEqual(mark.ink.minY, -2, accuracy: 1e-12); XCTAssertEqual(mark.ink.maxY, 8, accuracy: 1e-12)
            XCTAssertTrue((3...8).contains(mark.vertices.count))
        }
        XCTAssertNotEqual(composite[0].vertices[0].y, composite[1].vertices[0].y)
        XCTAssertTrue(try EnclosureGeometry.marks(.cancel, width: 0, height: 0, depth: 0, em: 20, xHeight: 8.62, character: true).isEmpty)
    }

    func testStrikeoutAndInvalidDimensions() throws {
        let line = try XCTUnwrap(EnclosureGeometry.marks(.sout, width: 10, height: 8, depth: 2, em: 20, xHeight: 8.62, character: false).first)
        XCTAssertEqual(line.ink.minY, 4.31, accuracy: 1e-12)
        XCTAssertEqual(line.ink.maxY - line.ink.minY, 1.6, accuracy: 1e-12)
        XCTAssertEqual(try EnclosureGeometry.logicalHeight(.sout, bodyHeight: 1, xHeight: 8.62, nominal: 20, rule: 0.04), 5.11, accuracy: 1e-12)
        XCTAssertEqual(try EnclosureGeometry.logicalHeight(.cancel, bodyHeight: 1, xHeight: 8.62, nominal: 20, rule: 0.04), 1)
        XCTAssertThrowsError(try EnclosureGeometry.marks(.cancel, width: .infinity, height: 1, depth: 0, em: 20, xHeight: 8, character: true))
    }
    func testPhaseGeometryReservesBodyOffsetAndIncludesInk() throws {
        let phase = try EnclosureGeometry.phase(width:10, height:8, depth:2, em:20, nominal:20, xHeight:8.62)
        XCTAssertEqual(phase.offset, (8 + 2 + 1.2 + 0.35 * 8.62) / 2 + 1.2, accuracy:1e-12)
        XCTAssertEqual(phase.mark.ink.minX, 0, accuracy:1e-12)
        XCTAssertEqual(phase.mark.ink.maxX, phase.offset + 10, accuracy:1e-12)
        XCTAssertEqual(phase.mark.ink.minY, -2 - 1.2 - 0.35 * 8.62, accuracy:1e-12)
        XCTAssertEqual(phase.mark.ink.maxY, 8, accuracy:1e-12)
        let empty = try EnclosureGeometry.phase(width:0, height:0, depth:0, em:10, nominal:20, xHeight:8.62)
        XCTAssertLessThanOrEqual(empty.mark.ink.maxX, empty.offset)
        XCTAssertThrowsError(try EnclosureGeometry.phase(width:.infinity, height:1, depth:0, em:20, nominal:20, xHeight:8))
    }

    func testActuarialAngleRuleAndPadding() throws {
        let plan = try EnclosureGeometry.angl(width:10,height:8,depth:2,em:20,rule:0.8)
        XCTAssertEqual(plan.offset, 0.7778, accuracy:1e-12)
        XCTAssertEqual(plan.width, 11.5556, accuracy:1e-12)
        XCTAssertEqual(plan.top, 11.2, accuracy:1e-12)
        XCTAssertEqual(plan.bottom, -5, accuracy:1e-12)
        XCTAssertEqual(plan.marks.count, 1)
        XCTAssertEqual(plan.marks[0].vertices.count, 6)
        XCTAssertThrowsError(try EnclosureGeometry.angl(width:1,height:1,depth:0,em:20,rule:0))
    }

}
