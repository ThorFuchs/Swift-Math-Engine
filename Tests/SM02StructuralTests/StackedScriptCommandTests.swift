import XCTest
import SwiftMathStructural

/// KaTeX's \overset, \underset and \stackrel (src/functions/mclass.ts).
final class StackedScriptCommandTests: XCTestCase {
    private func markup(_ tex: String) throws -> String { try MathMLEngine().render(tex).markup }
    private func plain(_ tex: String) throws -> String {
        try markup(tex).replacingOccurrences(of: #" data-[a-z-]+="[^"]*""#, with: "", options: .regularExpression)
    }

    func testStackedScriptsBecomeLimits() throws {
        XCTAssertTrue(try plain(#"\overset{a}{b}"#).contains("<mover"))
        XCTAssertTrue(try plain(#"\underset{a}{b}"#).contains("<munder"))
        XCTAssertTrue(try plain(#"\stackrel{a}{b}"#).contains("<mover"))
    }

    func testClasses() throws {
        // \stackrel is always a relation; \overset takes the base's binary or
        // relation class, and is ordinary otherwise.
        let relation = #"<mspace width="0.277777777778em"></mspace>"#
        XCTAssertTrue(try plain(#"a\stackrel{x}{y}b"#).contains(relation))
        XCTAssertTrue(try plain(#"a\overset{x}{=}b"#).contains(relation))
        XCTAssertFalse(try plain(#"a\overset{x}{y}b"#).contains("<mspace"))
        XCTAssertTrue(try plain(#"a\underset{x}{+}b"#).contains(#"<mspace width="0.222222222222em"></mspace>"#))
    }

    func testArgumentsAreRequired() throws {
        XCTAssertThrowsError(try markup(#"x^\overset{a}{b}"#))
        XCTAssertThrowsError(try markup(#"\overset{a}"#))
        XCTAssertNoThrow(try markup(#"x^{\overset{a}{b}}"#))
    }
}
