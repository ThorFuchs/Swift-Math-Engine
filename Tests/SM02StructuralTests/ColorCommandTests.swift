import XCTest
import SwiftMathStructural
import SwiftMathModel

/// KaTeX's \color and \textcolor (src/functions/color.js, Parser.parseColorGroup).
final class ColorCommandTests: XCTestCase {
    private func markup(_ tex: String) throws -> String { try MathMLEngine().render(tex).markup }

    func testColorsBecomeMathColor() throws {
        XCTAssertTrue(try markup(#"\color{red} x"#).contains(#"mathcolor="red""#))
        XCTAssertTrue(try markup(#"\textcolor{#0a0}{x}"#).contains(##"mathcolor="#0a0""##))
        // Six bare hex digits gain a leading #, as in KaTeX.
        XCTAssertTrue(try markup(#"\textcolor{ff8800}{x}"#).contains(##"mathcolor="#ff8800""##))
        // \color holds to the end of its group only.
        let scoped = try markup(#"a{\color{blue}b}c"#)
        let after = try XCTUnwrap(scoped.range(of: "</mstyle>")).upperBound
        XCTAssertTrue(scoped[after...].contains(">c</mi>"))
    }

    func testInvalidColorsAndBareArgumentsFail() throws {
        XCTAssertThrowsError(try markup(#"\color{#12}x"#))
        XCTAssertThrowsError(try markup(#"\textcolor{red blue}{x}"#))
        XCTAssertThrowsError(try markup(#"x^\color{red}y"#))
        XCTAssertNoThrow(try markup(#"x^{\color{red}y}"#))
    }

    func testPaintResolution() throws {
        XCTAssertEqual(MathColor(authored: "red")?.paint, DisplayColor(red: 255, green: 0, blue: 0))
        XCTAssertEqual(MathColor(authored: "RebeccaPurple")?.paint, DisplayColor(red: 0x66, green: 0x33, blue: 0x99))
        XCTAssertEqual(MathColor(authored: "#0a08")?.paint, DisplayColor(red: 0, green: 0xaa, blue: 0, alpha: 0x88))
        XCTAssertEqual(MathColor(authored: "beefed")?.spelling, "#beefed")
        // CSS ignores an unknown name, so the surrounding color stays.
        XCTAssertNotNil(MathColor(authored: "x"))
        XCTAssertNil(MathColor(authored: "x")?.paint)
        XCTAssertNil(MathColor(authored: "#12"))
    }
}
