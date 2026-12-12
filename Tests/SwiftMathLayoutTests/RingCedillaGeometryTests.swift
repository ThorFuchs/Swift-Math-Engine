import XCTest
@testable import SwiftMathLayout

final class RingCedillaGeometryTests: XCTestCase {
    func testPinnedFirstBaselineAboveAndBelow() {
        // Above accents use the existing x-height clearance.
        XCTAssertEqual(sharedTextAccentBaseline(placement: .above, baseHeight: 14, baseDepth: 4,
                                                accentDepth: 3, xHeight: 9), 8, accuracy: 0.000001)
        XCTAssertEqual(sharedTextAccentBaseline(placement: .above, baseHeight: 5, baseDepth: 4,
                                                accentDepth: 0, xHeight: 9), 0, accuracy: 0.000001)
        // For a below accent the vlist's depth is consumed in its clearance;
        // its resulting baseline coincides with the bottom of the base box.
        XCTAssertEqual(sharedTextAccentBaseline(placement: .below, baseHeight: 14, baseDepth: 4,
                                                accentDepth: 3, xHeight: 9), -4, accuracy: 0.000001)
        XCTAssertEqual(sharedTextAccentBaseline(placement: .below, baseHeight: 8, baseDepth: 0,
                                                accentDepth: 2, xHeight: 9), 0, accuracy: 0.000001)
    }
}
