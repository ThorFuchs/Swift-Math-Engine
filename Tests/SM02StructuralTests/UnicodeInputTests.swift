import Foundation
import XCTest
import SwiftMathML

/// Unicode input as KaTeX 0.19.1 reads it: superscript and subscript
/// characters become scripts, precomposed accented letters become accent
/// commands, and any other non-ASCII character is set as text, in math and in
/// \text alike.
final class UnicodeInputTests: XCTestCase {
    private func markup(_ tex: String) throws -> String {
        let markup = try MathMLEngine().render(tex, mode: .display).markup
        return markup.replacingOccurrences(of: #"<annotation encoding="application/x-tex">[^<]*</annotation>"#,
                                           with: "", options: .regularExpression)
    }

    func testScriptCharactersBecomeScripts() throws {
        XCTAssertEqual(try markup("x²"), try markup("x^{2}"))
        XCTAssertEqual(try markup("x₁²"), try markup("x_{1}^{2}"))
        XCTAssertEqual(try markup("a⁽ⁿ⁺¹⁾"), try markup("a^{(n+1)}"))
    }

    func testPrecomposedLettersBecomeAccents() throws {
        XCTAssertEqual(try markup("é"), try markup(#"\acute{e}"#))
        XCTAssertEqual(try markup("ǘ"), try markup(#"\acute{\ddot{u}}"#))
        XCTAssertEqual(try markup("ά"), try markup(#"\acute{α}"#))
    }

    func testOtherCharactersAreSetAsText() throws {
        XCTAssertTrue(try markup("試").contains(">試</mtext>"))
        XCTAssertTrue(try markup("a€b").contains(">€</mtext>"))
        XCTAssertTrue(try markup(#"\text{Привет}"#).contains(">П</mtext>"))
        let mixed = try markup(#"\text{é試}"#)
        XCTAssertTrue(mixed.contains(">é</mtext>") && mixed.contains(">試</mtext>"))
        XCTAssertTrue(try markup("۹۹^{۱۱}").contains("<msup>"))
    }

    func testTextInsideMathFontsKeepsUprightText() throws {
        let bold = try markup(#"\mathbf{\text{ab}}"#)
        XCTAssertTrue(bold.contains("font-weight:normal;font-style:normal\">a</mtext>"))
        XCTAssertFalse(bold.contains("mathvariant=\"bold\""))
        XCTAssertNoThrow(try markup(#"\mathbf{\KaTeX}"#))
        XCTAssertNoThrow(try markup(#"\mathsf{a\text{b}c}"#))
    }

    func testUnderlineInsideText() throws {
        let underlined = try markup(#"\text{a \underline{text} b}"#)
        XCTAssertTrue(underlined.contains("<munder"))
        XCTAssertTrue(underlined.contains(">t</mtext>"))
        XCTAssertEqual(try markup(#"\text{\underline x}"#), try markup(#"\text{\underline{x}}"#))
        XCTAssertThrowsError(try markup(#"\text{\underline}"#))
    }

    func testCombiningMarksBecomeAccents() throws {
        XCTAssertEqual(try markup("e\u{0301}"), try markup("é"))
        XCTAssertEqual(try markup("\\text{e\u{030B}}"), try markup(#"\text{\H{e}}"#))
        XCTAssertEqual(try markup("\\text{c\u{0327}}"), try markup(#"\text{\c{c}}"#))
    }
}
