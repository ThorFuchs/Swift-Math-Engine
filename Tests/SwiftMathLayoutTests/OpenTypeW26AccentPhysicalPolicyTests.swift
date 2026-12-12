import XCTest
import SwiftMathModel
@testable import SwiftMathLayout

final class OpenTypeW26AccentPhysicalPolicyTests: XCTestCase {
    func testStrict655656657FontUnitsAcrossNucleusSizesWithoutRoundTripPromotion() throws {
        for size in [10.0,11,14,20,40,55] {
            for height in [655.0,656,657] {
                let value = try OpenTypeAccentPhysicalPolicy.height(inkTop:height*(size/1000),nucleusSize:.init(size),
                    unitsPerEm:1000,threshold:.init(656))
                let observed = try XCTUnwrap(value)
                XCTAssertEqual(observed.flatten,height > 656)
                XCTAssertEqual(observed.inkTop.value,height,accuracy:1e-10)
            }
        }
    }

    func testMissingInkAndInkBelowBaselineDoNotRequestFlattening() throws {
        XCTAssertNil(try OpenTypeAccentPhysicalPolicy.height(inkTop:nil,nucleusSize:.init(20),unitsPerEm:1000,threshold:.init(656)))
        let below = try OpenTypeAccentPhysicalPolicy.height(inkTop:-3,nucleusSize:.init(20),unitsPerEm:1000,threshold:.init(656))
        XCTAssertFalse(try XCTUnwrap(below).flatten)
        XCTAssertThrowsError(try OpenTypeAccentPhysicalPolicy.height(inkTop:.infinity,nucleusSize:.init(20),unitsPerEm:1000,threshold:.init(656)))
    }
}
