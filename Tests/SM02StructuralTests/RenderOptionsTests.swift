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

    func testTrustLetsLinksAndHTMLCommandsTakeEffect() throws {
        // Untrusted, as by default: the command's name in the error colour.
        let untrusted = try markup(#"\href{https://katex.org}{x}"#, .init(errorColor: "#00f"))
        XCTAssertTrue(untrusted.contains(##"mathcolor="#0000ff""##)); XCTAssertFalse(untrusted.contains("href="))
        // Trusted: KaTeX's href.ts puts the link on the body's row.
        let link = try markup(#"a+\href{https://katex.org}{x^2}"#, .init(trust: .all))
        XCTAssertTrue(link.contains(#"<mrow href="https://katex.org"><msup><mi>x</mi><mn>2</mn></msup></mrow>"#), link)
        // \url draws its URL in typewriter type; a backslash escapes # $ % & ~ _ ^ { }.
        let url = try markup(#"\url{https://a.b/\%7e}"#, .init(trust: .all))
        XCTAssertTrue(url.contains(#"href="https://a.b/%7e""#)); XCTAssertTrue(url.contains("monospace"))
        // The html commands draw their body; their attributes exist only in HTML.
        XCTAssertEqual(body(try markup(#"a\htmlClass{c}{b}"#, .init(trust: .all))).contains(">b<"), true)
        XCTAssertThrowsError(try markup(#"\htmlData{key}{b}"#, .init(trust: .all)))
        XCTAssertNoThrow(try markup(#"\htmlData{a=1, b=x{,}y}{b}"#, .init(trust: .all)))
        // A policy limits the commands and the protocols.
        XCTAssertFalse(try markup(#"\href{javascript:x}{y}"#, .init(trust: .links)).contains("href="))
        XCTAssertTrue(try markup(#"\href{/docs}{y}"#, .init(trust: .links)).contains(#"href="/docs""#))
        XCTAssertFalse(try markup(#"\htmlId{i}{y}"#, .init(trust: .links)).contains(">y<"))
        // An encoded colon is never trusted.
        XCTAssertFalse(try markup(#"\href{javascript&colon;x}{y}"#, .init(trust: .all)).contains("href="))
        XCTAssertThrowsError(try markup("x", .init(trust: .init(commands: [#"\includegraphics"#]))))
    }

    func testProtocolFromURLFollowsKaTeX() {
        let cases: [(String, String?)] = [("https://x", "https"), (" \tHTTP:x", "http"), ("/a:b", "_relative"), ("a?b:c", "_relative"),
            ("x", "_relative"), ("java&colon;x", nil), ("a&#58;b", nil), ("a&#x003A;b", nil), ("1a:b", nil), ("a b:c", nil),
            ("c++.-1:x", "c++.-1")]
        for (url, expected) in cases { XCTAssertEqual(TrustPolicy.protocol(of: url), expected, url) }
    }

    func testParserAndMathMLLayoutOptions() throws {
        // colorIsTextColor: \color takes one argument, as \textcolor does.
        XCTAssertEqual(body(try markup(#"\color{red}{x}y"#, .init(colorIsTextColor: true))),
                       body(try markup(#"\textcolor{red}{x}y"#, .init())))
        XCTAssertNotEqual(body(try markup(#"\color{red}{x}y"#, .init())), body(try markup(#"\textcolor{red}{x}y"#, .init())))
        // A macro named \color still wins.
        XCTAssertEqual(body(try markup(#"\color{red}"#, .init(macros: [#"\color"#: "z"], colorIsTextColor: true))),
                       body(try markup(#"z{red}"#, .init())))
        // leqno: array.ts puts the label before the row's glue.
        let tagged = try MathMLEngine().render(#"x\tag{1}"#, mode: .display, options: .init(leqno: true)).markup
        let row = try XCTUnwrap(tagged.range(of: "<mtr>").map { tagged[$0.upperBound...] })
        XCTAssertTrue(row.hasPrefix(#"<mtd style="text-align:left">"#), String(row.prefix(80)))
        // enclose.ts: the \fcolorbox border is at least minRuleThickness.
        XCTAssertTrue(try markup(#"\fcolorbox{red}{blue}{x}"#, .init(minRuleThickness: 0.1)).contains("border: 0.1em solid red"))
        XCTAssertTrue(try markup(#"\fcolorbox{red}{blue}{x}"#, .init()).contains("border: 0.04em solid red"))
        XCTAssertThrowsError(try markup("x", .init(maxSize: .nan)))
        XCTAssertThrowsError(try markup("x", .init(minRuleThickness: .infinity)))
    }
}
