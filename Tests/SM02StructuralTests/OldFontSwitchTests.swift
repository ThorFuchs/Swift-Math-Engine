import XCTest
import SwiftMathStructural

/// KaTeX's old font switches (\rm, \bf, \it, \sf, \tt, \cal) and brace groups in text.
final class OldFontSwitchTests: XCTestCase {
    private func markup(_ tex: String) throws -> String { try MathMLEngine().render(tex).markup }

    func testMathSwitchesLastToTheEndOfTheGroup() throws {
        let scoped = try markup(#"{\bf x} y"#)
        XCTAssertTrue(scoped.contains(">𝐱</mi>"))
        XCTAssertTrue(scoped.contains(">y</mi>"))
        XCTAssertTrue(try markup(#"\cal A"#).contains(">𝒜</mi>"))
        // A later switch replaces the earlier one for the rest of the group.
        let replaced = try markup(#"\sf x \tt y"#)
        XCTAssertTrue(replaced.contains(">𝗑</mi>") && replaced.contains(">𝚢</mi>"))
        XCTAssertThrowsError(try markup(#"x^\rm a"#))
    }

    func testTextSwitchesReplaceTheWholeStyle() throws {
        let text = try markup(#"\text{{\it a} \bf b}"#)
        XCTAssertTrue(text.contains("font-weight:normal;font-style:italic\">a<"))
        XCTAssertTrue(text.contains("font-weight:bold;font-style:normal\">b<"))
        // \it then \bf is bold upright, as in KaTeX, not bold italic.
        XCTAssertTrue(try markup(#"\text{\it\bf c}"#).contains("font-weight:bold;font-style:normal\">c<"))
        XCTAssertTrue(try markup(#"\textit{a {b} c}"#).contains("font-style:italic\">b<"))
    }
}
