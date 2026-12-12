import XCTest
import SwiftMathStructural

/// KaTeX's phantom, smash and lap commands (phantom.js, smash.js, lap.js).
final class BoxCommandTests: XCTestCase {
    private func markup(_ tex: String) throws -> String { try MathMLEngine().render(tex).markup }

    func testMathMLFollowsKaTeX() throws {
        XCTAssertTrue(try markup(#"\phantom{x}"#).contains("<mphantom"))
        let horizontal = try markup(#"\hphantom{x}"#)
        XCTAssertTrue(horizontal.contains(#"height="0px" depth="0px""#) && horizontal.contains("<mphantom>"))
        XCTAssertTrue(try markup(#"\vphantom{x}"#).contains(#"width="0px""#))
        XCTAssertTrue(try markup(#"\smash{y}"#).contains(#"height="0px" depth="0px""#))
        let bottom = try markup(#"\smash[b]{y}"#)
        XCTAssertTrue(bottom.contains(#"depth="0px""#) && !bottom.contains(#"height="0px""#))
        // A letter other than t or b smashes neither, as in KaTeX.
        XCTAssertFalse(try markup(#"\smash[q]{y}"#).contains("0px"))
        XCTAssertTrue(try markup(#"\mathllap{x}"#).contains(#"lspace="-1width" width="0px""#))
        XCTAssertTrue(try markup(#"\mathclap{x}"#).contains(#"lspace="-0.5width" width="0px""#))
        let right = try markup(#"\mathrlap{x}"#)
        XCTAssertTrue(right.contains(#"width="0px""#) && !right.contains("lspace=\"-"))
        // \llap and kin take a \textrm argument.
        XCTAssertTrue(try markup(#"\llap{ab}"#).contains("<mtext"))
    }

    func testBoxCommandsAreNotScriptArguments() throws {
        XCTAssertThrowsError(try markup(#"x^\phantom y"#))
        XCTAssertNoThrow(try markup(#"x^{\phantom y}"#))
    }
}
