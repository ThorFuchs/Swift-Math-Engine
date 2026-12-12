import XCTest
import SwiftMathStructural

/// KaTeX's sizing commands (\tiny … \Huge), src/functions/sizing.js.
final class SizingCommandTests: XCTestCase {
    private func markup(_ tex: String) throws -> String { try MathMLEngine().render(tex).markup }

    func testSizeHoldsToTheEndOfTheGroupAsAbsoluteMathSize() throws {
        let scoped = try markup(#"a{\tiny b}c"#)
        XCTAssertTrue(scoped.contains(#"mathsize="0.5em""#))
        XCTAssertTrue(try MathMLEngine().render(#"a{\tiny b}c"#, options: .init(provenance: true)).markup.contains(#"mathsize="0.5em" data-tex-size="tiny""#))
        // c follows the closed size scope.
        let after = try XCTUnwrap(scoped.range(of: "</mstyle>")).upperBound
        XCTAssertTrue(scoped[after...].contains(">c</mi>"))
        XCTAssertTrue(try markup(#"\Huge x"#).contains(#"mathsize="2.488em""#))
        // An inner size replaces the outer one; it is not a relative step.
        let nested = try markup(#"\large x \small y"#)
        XCTAssertTrue(nested.contains(#"mathsize="1.2em""#) && nested.contains(#"mathsize="0.9em""#))
        XCTAssertTrue(try markup(#"\normalsize x"#).contains(#"mathsize="1em""#))
    }

    func testSizeIsNotAScriptArgument() throws {
        XCTAssertThrowsError(try markup(#"x^\large y"#))
        XCTAssertNoThrow(try markup(#"x^{\large y}"#))
    }
}
