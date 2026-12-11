import XCTest
import SwiftMathStructural

/// KaTeX's \cancel, \bcancel, \xcancel, \sout, \angl and \phase
/// (src/functions/enclose.ts).
final class EncloseCommandTests: XCTestCase {
    private func markup(_ tex: String) throws -> String { try MathMLEngine().render(tex).markup }

    func testNotationsBecomeMenclose() throws {
        let cases = [#"\cancel{x}"#: "updiagonalstrike", #"\bcancel{x}"#: "downdiagonalstrike",
                     #"\xcancel{x}"#: "updiagonalstrike downdiagonalstrike", #"\sout{x}"#: "horizontalstrike",
                     #"\angl{n}"#: "actuarial", #"\phase{x}"#: "phasorangle"]
        for (tex, notation) in cases {
            let output = try markup(tex)
            XCTAssertTrue(output.contains("<menclose"), tex)
            XCTAssertTrue(output.contains(#"notation=""# + notation + #"""#), tex)
        }
        // \angl's argument is text.
        XCTAssertTrue(try markup(#"\angl{n}"#).contains("<mtext"))
        XCTAssertTrue(try markup(#"\cancel{x+y}"#).contains("<mo"))
    }

    func testBareArgumentsFail() throws {
        XCTAssertThrowsError(try markup(#"x^\cancel{y}"#))
        XCTAssertNoThrow(try markup(#"x^{\cancel{y}}"#))
        XCTAssertNoThrow(try markup(#"\cancel x"#))
    }
}
