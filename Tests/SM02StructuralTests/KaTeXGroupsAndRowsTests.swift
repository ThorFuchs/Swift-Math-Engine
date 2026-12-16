import Foundation
import XCTest
import SwiftMathML

/// Inputs from KaTeX 0.19.1's own tests (katex-spec.ts, ss_data.yaml) that the
/// engine rejected or accepted against KaTeX: \begingroup scopes, \def in a
/// script, \cr followed by a bracket, row distances in every TeX unit,
/// operators and fractions in \operatorname, mixed table rules, boxes and
/// accents in text.
final class KaTeXGroupsAndRowsTests: XCTestCase {
    private func markup(_ tex: String, mode: MathMode = .display) throws -> String {
        let markup = try MathMLEngine().render(tex, mode: mode).markup
        return markup.replacingOccurrences(of: #"<annotation encoding="application/x-tex">[^<]*</annotation>"#,
                                           with: "", options: .regularExpression)
    }

    private func message(_ tex: String) -> String? {
        do { _ = try MathMLEngine().render(tex, mode: .display); return nil } catch {
            return (error as? FormulaFailure)?.diagnostics.first?.message ?? "\(error)"
        }
    }

    func testBeginGroupScopesDefinitions() throws {
        XCTAssertEqual(try markup(#"\begingroup xy \endgroup"#), try markup("xy"))
        XCTAssertEqual(try markup(#"\def\a{1}\begingroup\def\a{2}\a\endgroup\a"#), try markup("21"))
        XCTAssertEqual(try markup(#"\text{\begingroup a\endgroup b}"#), try markup(#"\text{ab}"#))
    }

    func testUnbalancedGroupsAreRejectedAsKaTeXDoes() {
        XCTAssertEqual(message(#"\endgroup"#), #"Unexpected \endgroup"#)
        XCTAssertEqual(message(#"\begingroup x"#), #"Expected \endgroup"#)
        XCTAssertEqual(message(#"{\begingroup x}\endgroup"#), #"Expected \endgroup before }"#)
    }

    func testDefinitionAsAScriptIsRejected() {
        XCTAssertEqual(message(#"2^\def\foo{1}2"#), #"Got function '\def' with no arguments as superscript"#)
        XCTAssertEqual(message(#"2_\gdef\foo{1}2"#), #"Got function '\gdef' with no arguments as subscript"#)
    }

    func testCrKeepsAFollowingBracketAsContent() throws {
        // KaTeX defines \cr as \\\relax, so [c] starts the next cell, as it
        // does after a space.
        XCTAssertEqual(try markup(#"\begin{matrix}a&b\cr[c]&d\end{matrix}"#),
                       try markup(#"\begin{matrix}a&b\\ [c]&d\end{matrix}"#))
    }

    func testRowDistancesAcceptEveryTeXUnit() throws {
        for unit in ["pt", "mm", "cm", "in", "bp", "pc", "dd", "cc", "nd", "nc", "sp", "px", "em", "ex", "mu"] {
            for environment in ["matrix", "aligned", "array}{c"] {
                let tex = #"\begin{"# + environment + #"}a\\[2"# + unit + #"]b\end{"# + environment.prefix { $0 != "}" } + "}"
                XCTAssertNoThrow(try markup(tex), tex)
            }
        }
        // 1in is 72.27pt, and a px is a big point, as in KaTeX's units.ts.
        XCTAssertEqual(try markup(#"\begin{matrix}a\\[1in]b\end{matrix}"#), try markup(#"\begin{matrix}a\\[72.27pt]b\end{matrix}"#))
        XCTAssertEqual(try markup(#"\begin{matrix}a\\[3px]b\end{matrix}"#), try markup(#"\begin{matrix}a\\[3bp]b\end{matrix}"#))
        XCTAssertEqual(message(#"\begin{matrix}a\\[2qq]b\end{matrix}"#), "Invalid unit: 'qq'")
    }

    func testRelaxEndsTheTokensBeforeIt() throws {
        // \newline is \\\relax: the bracket after it is content, not a distance.
        XCTAssertEqual(try markup(#"\begin{matrix}a\newline[2pt]b\end{matrix}"#),
                       try markup(#"\begin{matrix}a\\ [2pt]b\end{matrix}"#))
        XCTAssertEqual(try markup(#"x\relax^2"#), try markup("x^2"))
        XCTAssertEqual(try markup(#"\text{a\relax b}"#), try markup(#"\text{ab}"#))
        // The number of a size does not run on into a unit after \relax.
        XCTAssertNotNil(message(#"\kern2\relax em"#))
        XCTAssertNoThrow(try markup(#"\kern2em"#))
    }

    func testOperatorNameKeepsOperatorsAndUnknownLeaves() throws {
        for tex in [#"\operatorname{x*Π∑\Pi\sum\frac a b}"#, #"\operatorname*{x*Π∑\Pi\sum\frac a b}\limits_y x"#] {
            let output = try markup(tex)
            XCTAssertTrue(output.contains("<mfrac>"), tex)
            XCTAssertTrue(output.contains(#"<mo largeop="true""#), tex)
        }
    }

    func testRepeatedRulesOfMixedStyleAreAccepted() throws {
        // KaTeX's MathML keeps the first rule's style at a boundary.
        XCTAssertNoThrow(try markup(#"\begin{array}{|rl:c||}a&b&c\\ \hline \hdashline d&e&f\end{array}"#))
        XCTAssertNoThrow(try markup(#"\begin{array}{c::c|||c}a&b&c\\ \hline\hline\hline d&e&f\end{array}"#))
    }

    func testPhantomsAndReflectionInsideText() throws {
        XCTAssertTrue(try markup(#"\text{a \phantom{123}} b"#).contains("<mphantom>"))
        for tex in [#"\text{\reflectbox{abc}}"#, #"\text{a\hphantom{12}b\smash{y}}"#, #"\text{\vphantom{y}x}"#] {
            XCTAssertNoThrow(try markup(tex), tex)
        }
    }

    func testTextAccentsOnDotlessLetters() throws {
        XCTAssertTrue(try markup(#"\text{\'\i}"#).contains("ı"))
        XCTAssertTrue(try markup(#"\text{\^{\j}}"#).contains("ȷ"))
    }
}
