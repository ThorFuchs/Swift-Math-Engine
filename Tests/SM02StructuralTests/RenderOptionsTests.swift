import XCTest
import SwiftMathStructural

/// KaTeX's render options (https://katex.org/docs/options) on the MathML engine.
final class RenderOptionsTests: XCTestCase {
    private func markup(_ tex: String, _ options: RenderOptions) throws -> String {
        try MathMLEngine().render(tex, options: options).markup
    }
    private func body(_ markup: String) -> String {
        markup.replacingOccurrences(of: #"<annotation[^>]*>.*?</annotation>"#, with: "", options: .regularExpression)
    }

    func testMacrosExpandLikeKaTeXsBuiltins() throws {
        let options = RenderOptions(macros: [#"\RR"#: #"\mathbb{R}"#, #"\abs"#: #"\left|#1\right|"#, #"\pair"#: "(#1,#2)"])
        XCTAssertEqual(body(try markup(#"\RR^n"#, options)), body(try markup(#"\mathbb{R}^n"#, .init())))
        XCTAssertEqual(body(try markup(#"\abs{x}"#, options)), body(try markup(#"\left|x\right|"#, .init())))
        XCTAssertEqual(body(try markup(#"\pair ab"#, options)), body(try markup("(a,b)", .init())))
        // A macro may use another one; the result is rescanned.
        let nested = RenderOptions(macros: [#"\RR"#: #"\mathbb{R}"#, #"\RRn"#: #"\RR^n"#])
        XCTAssertEqual(body(try markup(#"\RRn"#, nested)), body(try markup(#"\mathbb{R}^n"#, .init())))
        // A definition in the source takes precedence; the option replaces a builtin.
        XCTAssertEqual(body(try markup(#"\def\RR{x}\RR"#, options)), body(try markup("x", .init())))
        XCTAssertEqual(body(try markup(#"\R"#, .init(macros: [#"\R"#: "y"]))), body(try markup("y", .init())))
        // Without the option the name stays undefined.
        XCTAssertThrowsError(try markup(#"\RR"#, .init()))
        // Recursion ends at the expansion budget.
        XCTAssertThrowsError(try markup(#"\loop"#, .init(macros: [#"\loop"#: #"\loop"#])))
    }

    func testInvalidOptionsAreRequestFailures() {
        for options in [RenderOptions(macros: ["RR": "x"]), RenderOptions(errorColor: "red"), RenderOptions(errorColor: "#12345")] {
            XCTAssertThrowsError(try markup("x", options)) { error in
                XCTAssertEqual((error as? MathMLFailure)?.stage, .request)
            }
        }
    }

    func testThrowOnErrorFalseDrawsTheSourceInTheErrorColour() throws {
        XCTAssertThrowsError(try markup(#"\frac{1"#, .init()))
        let document = try MathMLEngine().render(#"\frac{1<"#, mode: .display, options: .init(throwOnError: false, errorColor: "#00F"))
        XCTAssertEqual(document.markup, #"<math xmlns="http://www.w3.org/1998/Math/MathML" display="block"><semantics>"#
            + ##"<mtext mathcolor="#0000ff">\frac{1&lt;</mtext><annotation encoding="application/x-tex">\frac{1&lt;</annotation>"##
            + "</semantics></math>")
        XCTAssertFalse(document.diagnostics.isEmpty)
        XCTAssertEqual(document.diagnostics.first?.severity, .error)
        // A formula that compiles is unaffected.
        XCTAssertEqual(try markup("x", .init(throwOnError: false)), try markup("x", .init()))
    }
}
