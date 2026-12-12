import XCTest
import SwiftMathStructural

/// KaTeX's \mathord, \mathbin, \mathrel, \mathopen, \mathclose, \mathpunct,
/// \mathinner and \@binrel (src/functions/mclass.ts).
final class MathClassCommandTests: XCTestCase {
    private func markup(_ tex: String) throws -> String { try MathMLEngine().render(tex).markup }
    private func plain(_ tex: String) throws -> String {
        try markup(tex).replacingOccurrences(of: #" data-[a-z-]+="[^"]*""#, with: "", options: .regularExpression)
    }
    private let thin = #"<mspace width="0.166666666667em"></mspace>"#
    private let medium = #"<mspace width="0.222222222222em"></mspace>"#
    private let thick = #"<mspace width="0.277777777778em"></mspace>"#

    func testClassesSpaceTheirNeighbours() throws {
        XCTAssertTrue(try plain(#"a\mathbin{x}b"#).contains(medium))
        XCTAssertTrue(try plain(#"a\mathrel{x}b"#).contains(thick))
        XCTAssertTrue(try plain(#"a\mathinner{x}b"#).contains(thin))
        XCTAssertTrue(try plain(#"a\mathpunct{x}b"#).contains(thin))
        XCTAssertFalse(try plain(#"a\mathord{+}b"#).contains("<mspace"))
        XCTAssertFalse(try plain(#"\mathopen{x}a\mathclose{y}"#).contains("<mspace"))
        // A leading binary operator becomes ordinary, as in TeX.
        XCTAssertFalse(try plain(#"\mathbin{x}b"#).contains("<mspace"))
    }

    func testBinrelTakesTheClassOfItsFirstArgument() throws {
        XCTAssertTrue(try plain(#"a\@binrel{+}{x}b"#).contains(medium))
        XCTAssertTrue(try plain(#"a\@binrel{=}{x}b"#).contains(thick))
        XCTAssertFalse(try plain(#"a\@binrel{y}{x}b"#).contains("<mspace"))
        XCTAssertFalse(try plain(#"a\@binrel{+}{x}b"#).contains("+</mo>"))
    }

    func testCommandsArePrimitive() throws {
        XCTAssertNoThrow(try markup(#"x^\mathrel{=}"#))
        XCTAssertNoThrow(try markup(#"x_\mathbin+"#))
        XCTAssertThrowsError(try markup(#"\mathbin"#))
    }

    func testFactorialAndQuestionMarkAreClosing() throws {
        // KaTeX's ! and ? are close atoms: no space before a relation's own.
        let markup = try plain("n!=a?")
        XCTAssertTrue(markup.contains(">!</mo>") && markup.contains(">?</mo>"))
        XCTAssertTrue(markup.contains(#"<mspace width="0.277777777778em"></mspace>"#))
    }
}
