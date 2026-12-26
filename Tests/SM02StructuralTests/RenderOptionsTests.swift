import XCTest
import SwiftMathML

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

    /// The macros option replaces builtins the first expansion stage rewrites. Expectations read from KaTeX 0.19.1.
    func testOptionMacrosReplaceAccentsAndExpandedBuiltins() throws {
        let cases: [(source: String, macros: [String: String], same: String)] = [
            (#"\v+1"#, [#"\v"#: "a"], "a+1"),
            (#"\v{x}"#, [#"\v"#: "a"], "a{x}"),
            (#"\'+1"#, [#"\'"#: "a"], "a+1"),
            (#"\cdots+1"#, [#"\cdots"#: "a"], "a+1"),
            (#"\underline{x}"#, [#"\underline"#: "a#1"], "ax"),
            (#"\TextOrMath{x}{y}"#, [#"\TextOrMath"#: "a"], "a{x}{y}"),
            (#"\let\w=\v\w"#, [#"\v"#: "a"], "a"),
            (#"\text{\v+1}"#, [#"\v"#: "a"], #"\text{a+1}"#),
            // A definition in the source wins, within its group.
            (#"\def\v{b}\v"#, [#"\v"#: "a"], "b"),
            (#"{\def\v{b}\v}\v"#, [#"\v"#: "a"], "{b}a"),
            // Another macro leaves the accent alone.
            (#"\v{x}"#, [#"\w"#: "a"], #"\check{x}"#)
        ]
        for (source, macros, same) in cases {
            XCTAssertEqual(body(try markup(source, .init(macros: macros))), body(try markup(same, .init())), "\(source) \(macros)")
        }
    }

    func testInvalidOptionsAreRequestFailures() {
        for options in [RenderOptions(macros: ["RR": "x"]), RenderOptions(errorColor: "red"), RenderOptions(errorColor: "#12345")] {
            XCTAssertThrowsError(try markup("x", options)) { error in
                XCTAssertEqual((error as? FormulaFailure)?.stage, .request)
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

    func testMaxExpandBoundsMacroExpansionAsKaTeXDoes() throws {
        // Ten nested authored macros and five option macros.
        let chain = #"\def\a{x}\def\b{\a\a}\def\c{\b\b}\def\d{\c\c}\c"#
        XCTAssertNoThrow(try markup(chain, .init()))
        XCTAssertNoThrow(try markup(chain, .init(maxExpand: 7)))
        XCTAssertThrowsError(try markup(chain, .init(maxExpand: 6))) { error in
            XCTAssertTrue((error as? FormulaFailure)?.diagnostics.first?.message.contains("maxExpand") == true, "\(error)")
        }
        XCTAssertThrowsError(try markup(#"\RR"#, .init(macros: [#"\RR"#: "x"], maxExpand: 0)))
        XCTAssertNoThrow(try markup("x+y", .init(maxExpand: 0)))
        // Authored and option expansions count together.
        let mixed = RenderOptions(macros: [#"\RR"#: #"\mathbb{R}"#], maxExpand: 2)
        XCTAssertNoThrow(try markup(#"\def\a{\RR}\a"#, mixed))
        XCTAssertThrowsError(try markup(#"\def\a{\RR}\a\a"#, mixed))
        // A limit above the default budget raises it; nil leaves the budget.
        let deep = String(repeating: #"\RR"#, count: 1_500)
        XCTAssertThrowsError(try markup(deep, .init(macros: [#"\RR"#: "x"])))
        XCTAssertNoThrow(try markup(deep, .init(macros: [#"\RR"#: "x"], maxExpand: 2_000)))
        XCTAssertThrowsError(try markup(#"\def\a{\a}\a"#, .init(maxExpand: nil)))
        XCTAssertThrowsError(try markup("x", .init(maxExpand: -1))) { error in
            XCTAssertEqual((error as? FormulaFailure)?.stage, .request)
        }
    }

    func testArrayStretchIsReadAsKaTeXReadsIt() throws {
        // The MathML engine accepts and rejects what KaTeX's parseArray does.
        let array = #"\begin{array}{cc}a&b\\c&d\end{array}"#
        XCTAssertNoThrow(try markup(#"\def\arraystretch{1.5}"# + array, .init()))
        XCTAssertNoThrow(try markup(array, .init(macros: [#"\arraystretch"#: "1.5"])))
        XCTAssertThrowsError(try markup(#"\def\arraystretch{0}"# + array, .init()))
        XCTAssertThrowsError(try markup(array, .init(macros: [#"\arraystretch"#: "none"])))
    }

    func testGlobalDefinitionsCarryToTheNextFormula() throws {
        let engine = MathMLEngine()
        let given = RenderOptions(macros: [#"\RR"#: #"\mathbb{R}"#])
        // \gdef and \global\def are global; \def is local to the formula.
        let first = try engine.render(#"\gdef\f#1{f(#1)}\global\def\g{G}\def\h{H}\f x"#, options: given)
        XCTAssertEqual(first.macros, [#"\RR"#: #"\mathbb{R}"#, #"\f"#: "f(#1)", #"\g"#: "G"])
        var next = given; next.macros = first.macros
        XCTAssertEqual(body(try markup(#"\f\g"#, next)), body(try markup("f(G)", .init())))
        XCTAssertThrowsError(try markup(#"\h"#, next))
        // With globalGroup, definitions outside any group are global too.
        let grouped = try engine.render(#"\def\h{H}\newcommand{\k}[2]{#2#1}{\def\l{L}}h"#, options: .init(globalGroup: true))
        XCTAssertEqual(grouped.macros, [#"\h"#: "H", #"\k"#: "#2#1"])
        // A later local definition does not replace the global one.
        let shadowed = try engine.render(#"\gdef\a{A}{\def\a{B}}\a"#, options: .init())
        XCTAssertEqual(shadowed.macros, [#"\a"#: "A"])
        // Spelling: a control word keeps its space before a letter.
        XCTAssertEqual(try engine.render(#"\gdef\a{\alpha x}"#, options: .init()).macros[#"\a"#], #"\alpha x"#)
        // Definitions a macro string cannot carry are left out.
        let lost = try engine.render(#"\gdef\d#1.{#1}\gdef\u#1{u}\gdef\v{v}"#, options: .init())
        XCTAssertEqual(lost.macros, [#"\v"#: "v"])
        // A formula drawn as its error keeps the given macros.
        let failed = try engine.render(#"\gdef\z{z}\frac{"#, options: .init(macros: [#"\RR"#: "R"], throwOnError: false))
        XCTAssertEqual(failed.macros, [#"\RR"#: "R"])
    }
}
