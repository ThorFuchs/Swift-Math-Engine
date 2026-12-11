import XCTest
import SwiftMathStructural

/// KaTeX's \fbox, \colorbox, \fcolorbox (src/functions/enclose.ts) and its
/// \boxed macro.
final class FrameBoxCommandTests: XCTestCase {
    private func markup(_ tex: String) throws -> String { try MathMLEngine().render(tex).markup }

    func testFramesBecomeMencloseAndMpadded() throws {
        let fbox = try markup(#"\fbox{ab}"#)
        XCTAssertTrue(fbox.contains(#"notation="box""#))
        XCTAssertTrue(fbox.contains("<mtext"))
        let colorbox = try markup(#"\colorbox{yellow}{x}"#)
        XCTAssertTrue(colorbox.contains(#"width="+6pt" height="+6pt" lspace="3pt" voffset="3pt" mathbackground="yellow""#))
        let both = try markup(##"\fcolorbox{red}{#ccf}{x}"##)
        XCTAssertTrue(both.contains(##"style="border: 0.04em solid red" mathbackground="#ccf""##))
        // \boxed is \fbox{$\displaystyle{#1}$}: math, in display style.
        let boxed = try markup(#"\boxed{\frac{a}{b}}"#)
        XCTAssertTrue(boxed.contains(#"notation="box""#))
        XCTAssertTrue(boxed.contains(#"displaystyle="true""#))
        XCTAssertTrue(boxed.contains("<mfrac"))
    }

    func testTextArgumentsAllowMath() throws {
        let mixed = try markup(#"\colorbox{red}{a $x^2$}"#)
        XCTAssertTrue(mixed.contains("<msup"))
        XCTAssertTrue(mixed.contains("<mtext"))
    }

    func testInvalidArgumentsFail() throws {
        XCTAssertThrowsError(try markup(#"\colorbox{#12}{x}"#))
        XCTAssertThrowsError(try markup(#"\fcolorbox{red}{x}"#))
        XCTAssertThrowsError(try markup(#"x^\fbox{y}"#))
        XCTAssertNoThrow(try markup(#"x^{\fbox{y}}"#))
    }
}
