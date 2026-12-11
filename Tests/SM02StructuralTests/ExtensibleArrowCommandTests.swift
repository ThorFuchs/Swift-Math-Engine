import XCTest
import SwiftMathStructural
import SwiftMathModel

/// KaTeX's extensible arrows (src/functions/arrow.ts).
final class ExtensibleArrowCommandTests: XCTestCase {
    private func markup(_ tex: String) throws -> String { try MathMLEngine().render(tex).markup }

    func testArrowsBecomeStretchyOperators() throws {
        let over = try markup(#"\xrightarrow{f}"#)
        XCTAssertTrue(over.contains("<mover"))
        XCTAssertTrue(over.contains(#"<mo stretchy="true" minsize="1.75em">→</mo><mpadded width="+0.6em" lspace="0.3em">"#))
        let both = try markup(#"\xleftarrow[g]{f}"#)
        XCTAssertTrue(both.contains("<munderover"))
        XCTAssertEqual(both.components(separatedBy: "<mpadded").count - 1, 2)
        // Every arrow parses, with and without its optional argument.
        for arrow in ExtensibleArrow.allCases {
            XCTAssertNoThrow(try markup("\\" + arrow.rawValue + "{a}"), arrow.rawValue)
            XCTAssertNoThrow(try markup("\\" + arrow.rawValue + "[b]{}"), arrow.rawValue)
            XCTAssertTrue(try markup("\\" + arrow.rawValue + "{a}").contains(">" + arrow.mathMLOperator + "</mo>"), arrow.rawValue)
        }
    }

    func testArgumentsAreRequired() throws {
        XCTAssertThrowsError(try markup(#"x^\xrightarrow{y}"#))
        XCTAssertNoThrow(try markup(#"x^{\xrightarrow{y}}"#))
        XCTAssertNoThrow(try markup(#"a\xrightarrow b"#))
    }
}
