import XCTest
import SwiftMathStructural

/// KaTeX's builtin macros (src/macros.ts) and its kerns (src/functions/kern.ts).
final class BuiltinMacroCommandTests: XCTestCase {
    private func markup(_ tex: String) throws -> String { try MathMLEngine().render(tex).markup }
    private func plain(_ tex: String) throws -> String {
        try markup(tex).replacingOccurrences(of: #" data-[a-z-]+="[^"]*""#, with: "", options: .regularExpression)
    }
    private func body(_ tex: String) throws -> String {
        let text = try plain(tex)
        guard let start = text.range(of: "<semantics>"), let end = text.range(of: "<annotation") else { return text }
        return String(text[start.upperBound..<end.lowerBound])
    }

    func testKernsBecomeSpaces() throws {
        XCTAssertTrue(try plain(#"a\kern1em b"#).contains(#"<mspace width="1em"></mspace>"#))
        XCTAssertTrue(try plain(#"a\hskip{2pt}b"#).contains(#"<mspace width="2pt"></mspace>"#))
        XCTAssertTrue(try plain(#"a\mskip9mu b"#).contains(#"<mspace width="0.5em"></mspace>"#))
        XCTAssertTrue(try plain(#"a\mkern-3mu b"#).contains("margin-inline-start:-0.166666666667em"))
        XCTAssertThrowsError(try markup(#"a\kern b"#))
    }

    func testRulesBecomePaddedSpaces() throws {
        XCTAssertTrue(try plain(#"\rule{1em}{2pt}"#).contains(
            #"<mpadded height="0em" voffset="0em"><mspace width="1em" height="2pt" mathbackground="currentcolor"></mspace></mpadded>"#))
        XCTAssertTrue(try plain(#"\rule[-1ex]{2pt}{3ex}"#).contains(#"height="-1ex" depth="1ex" voffset="-1ex""#))
        XCTAssertThrowsError(try markup(#"\rule{1em}"#))
        XCTAssertThrowsError(try markup(#"\rule[1em{1em}{1em}"#))
    }

    func testRaisedCenteredShadowedAndHBoxes() throws {
        XCTAssertTrue(try plain(#"a\raisebox{0.25em}{$b$}c"#).contains(#"<mpadded voffset="0.25em">"#))
        XCTAssertTrue(try plain(#"\vcenter{x}"#).contains(#"<mrow><mpadded class="vcenter"><mi>x</mi></mpadded></mrow>"#))
        XCTAssertTrue(try plain(#"\pmb{\mu}"#).contains(#"<mstyle style="text-shadow: 0.02em 0.01em 0.04px"><mi>μ</mi></mstyle>"#))
        XCTAssertTrue(try plain(#"\hbox{x}"#).contains(#">x</mtext>"#))
        XCTAssertTrue(try plain(#"x^\hbox{a}"#).contains(#">a</mtext>"#))
        XCTAssertThrowsError(try markup(#"x^\raisebox{1em}{a}"#))
        XCTAssertThrowsError(try markup(#"\raisebox{1em}"#))
    }

    func testStyledUnicodeLettersInText() throws {
        XCTAssertTrue(try plain(#"\text{𝐀}"#).contains("<mtext>𝐀</mtext>"))
        XCTAssertTrue(try plain(#"\text{a𝔄b}"#).contains("<mtext>𝔄</mtext>"))
        XCTAssertTrue(try plain(#"\textbf{𝟎}"#).contains("<mtext>𝟎</mtext>"))
        XCTAssertTrue(try plain(#"\text{ℝ}"#).contains("<mtext>R</mtext>"))
    }

    func testTextSymbols() throws {
        for (tex, text) in [(#"\text{\ae}"#, "æ"), (#"\text{\textendash}"#, "–"), (#"\text{''}"#, "”"),
                            (#"\text{`}"#, "‘"), (#"\text{·}"#, "⋅"), (#"\text{\textbackslash}"#, "\\")] {
            XCTAssertTrue(try plain(tex).contains(">" + text + "</mtext>"), tex)
        }
        XCTAssertTrue(try plain(#"\text{\checkmark}"#).contains("<mtext>✓</mtext>"))
        XCTAssertTrue(try plain(#"\text{ℎ}"#).contains("<mtext>h</mtext>"))
    }

    func testPrimesAreSuperscripts() throws {
        XCTAssertEqual(try body("x'"), try body(#"x^\prime"#))
        XCTAssertEqual(try body("x_1'"), try body(#"x_1^\prime"#))
        XCTAssertTrue(try body("x''^2").hasPrefix("<msup><mi>x</mi><mrow><mo"))
        XCTAssertTrue(try body("x''^2").hasSuffix("′</mo><mn>2</mn></mrow></msup>"))
        XCTAssertTrue(try body(#"\rq"#).hasPrefix("<msup><mrow></mrow><mo"))
        XCTAssertThrowsError(try markup("x^2'"))
        XCTAssertThrowsError(try markup("x''^"))
    }

    func testSmallSymbolsAndMacros() throws {
        XCTAssertTrue(try plain(#"\ulcorner x\lrcorner"#).contains(">⌜</mo>"))
        XCTAssertTrue(try plain(#"⌞x⌟"#).contains(">⌟</mo>"))
        XCTAssertTrue(try plain(#"\imageof"#).contains(">⊷</mo>"))
        XCTAssertTrue(try plain(#"a\not=b"#).contains(#"<mpadded width="0px"><mo"#))
        XCTAssertEqual(try body("∌"), try body(#"\not\ni"#))
        XCTAssertEqual(try body(#"a\dots b"#), try body(#"a\ldots b"#))
        XCTAssertEqual(try body(#"a\dots+b"#), try body(#"a\cdots+b"#))
        XCTAssertEqual(try body(#"(a\dotso)"#), try body(#"(a\ldots\,)"#))
        XCTAssertEqual(try body(#"a\dotsc,"#), try body(#"a\ldots,"#))
        XCTAssertEqual(try body(#"\Braket{a|b}"#), try body(#"\left\langle a\,\middle\vert\,b\right\rangle"#))
        XCTAssertEqual(try body(#"\Set{x||y}"#), try body(#"\left\{\:x\;\middle\Vert\;y\:\right\}"#))
        XCTAssertEqual(try body(#"\set{x|y|z}"#), try body(#"\{\,x\mid y|z\,\}"#))
        XCTAssertEqual(try body(#"\operatorname@{f}"#), try body(#"\operatorname{f}"#))
        XCTAssertEqual(try body(#"\textregistered"#), try body(#"\circledR"#))
        XCTAssertTrue(try plain("Ð").contains(">Ð</mtext>"))
        for tex in [#"\TeX"#, #"\LaTeX"#, #"\KaTeX"#, #"\text{a\kern1em b\raisebox{1pt}{c}}"#, #"\text{a {\small b} \scriptstyle c}"#] {
            XCTAssertTrue(try plain(tex).contains("<mtext"), tex)
        }
        XCTAssertThrowsError(try markup(#"\bra@ket{a}"#))
    }

    func testDocumentationLeftovers() throws {
        XCTAssertEqual(try body("a%comment"), try body("a"))
        XCTAssertEqual(try body("a%c\nb"), try body("ab"))
        for (accent, math) in [(#"\'"#, #"\acute"#), (#"\^"#, #"\hat"#), (#"\""#, #"\ddot"#), (#"\v"#, #"\check"#),
                               (#"\r"#, #"\mathring"#), (#"\u"#, #"\breve"#), (#"\="#, #"\bar"#), (#"\~"#, #"\tilde"#)] {
            XCTAssertEqual(try body(accent + "{a}"), try body(math + "{a}"), accent)
        }
        XCTAssertTrue(try plain(#"\text{\'{a}}"#).contains("<mtext"))
        XCTAssertTrue(try plain(#"\text{\sout{abc}}"#).contains(#"<menclose notation="horizontalstrike"><mrow><mtext"#))
        XCTAssertTrue(try plain(#"{=}\llap{/\,}"#).contains(#"width="0px""#))
        XCTAssertTrue(try plain(#"\text{a\,b}"#).contains(#"<mspace width="0.166666666667em">"#))
        XCTAssertEqual(try body(#"a\\b"#), try body(#"\begin{array}{l}a\\b\end{array}"#))
        XCTAssertEqual(try body(#"a\newline b"#), try body(#"a\\b"#))
        XCTAssertEqual(try body(#"\begin{matrix}a\\b\end{matrix}"#).contains("mtable"), true)
        XCTAssertThrowsError(try markup(#"{a\\b}"#))
    }

    func testGapClosingCommands() throws {
        // Untrusted HTML extensions and \includegraphics: KaTeX's red command name.
        for (tex, name) in [(#"\href{https://a.b/%20}{x}"#, "href"), (#"\url{https://a.b}"#, "url"),
                            (#"\htmlData{key=a%b}{x}"#, "htmlData"), (#"\includegraphics[height=1em]{a.png}"#, "includegraphics")] {
            let text = try plain(tex)
            XCTAssertTrue(text.contains(##"mathcolor="#cc0000""##), tex)
            XCTAssertEqual(text.components(separatedBy: "</mtext>").count - 1, name.count + 1, tex)
        }
        // \verb: its characters as monospaced text, up to the same delimiter.
        let verb = try plain(#"\verb!x^{2}!"#)
        XCTAssertTrue(verb.contains("font-family:monospace"))
        for character in ["x", "^", "{", "2", "}"] { XCTAssertTrue(verb.contains(">" + character + "</mtext>"), character) }
        XCTAssertThrowsError(try markup(#"\verb|x"#))
        // \H in math, the no-break space and \char's smiley.
        XCTAssertTrue(try plain(#"\H{a}"#).contains("˝</mo></mover>"))
        XCTAssertEqual(try body("a\u{00A0}b"), try body(#"a\nobreakspace b"#))
        XCTAssertTrue(try plain(#"\char"263a"#).contains(#"<mi mathvariant="normal">☺</mi>"#))
        // reflectbox.ts: a mirrored style around the body; \mapsfrom and ↤ a mirrored ↦.
        XCTAssertTrue(try plain(#"\mathreflectbox{x^2}"#).contains(#"<mstyle style="transform: scaleX(-1)"><msup>"#))
        XCTAssertTrue(try plain(#"\reflectbox{ab}"#).contains("<mtext"))
        XCTAssertEqual(try body("↤"), try body(#"\mapsfrom"#))
        XCTAssertTrue(try plain(#"\mapsfrom"#).contains("↦"))
    }

    func testCommutativeDiagrams() throws {
        func display(_ tex: String) throws -> String {
            try MathMLEngine().render(tex, mode: .display).markup
                .replacingOccurrences(of: #" data-[a-z-]+="[^"]*""#, with: "", options: .regularExpression)
        }
        // cd.ts: KaTeX's table spacing, a 3em horizontal arrow with its labels.
        let horizontal = try display(#"\begin{CD}A @>a>b> B @<<< C\end{CD}"#)
        XCTAssertTrue(horizontal.contains(#"<mtable rowspacing="0.25em" columnspacing="0.5em">"#))
        XCTAssertTrue(horizontal.contains(#"<munderover><mo stretchy="true" minsize="3.0em">→</mo>"#))
        XCTAssertTrue(horizontal.contains(#"<mo stretchy="true" minsize="3.0em">←</mo>"#))
        XCTAssertEqual(horizontal.components(separatedBy: "<mtd").count - 1, 5)
        // A vertical arrow: \Big delimiter between zero-width script labels.
        let vertical = try display(#"\begin{CD}A\\ @VfVgV @AAA @| @.\\ B\end{CD}"#)
        XCTAssertTrue(vertical.contains(#"<mpadded width="0" lspace="-1width" voffset="0.7em"><mrow><mi>f</mi></mrow></mpadded>"#))
        XCTAssertTrue(vertical.contains(#"minsize="1.8em" maxsize="1.8em">↓</mo>"#))
        XCTAssertTrue(vertical.contains(#"minsize="1.8em" maxsize="1.8em">↑</mo>"#))
        XCTAssertTrue(vertical.contains(#"maxsize="1.8em">∥</mo>"#))
        XCTAssertEqual(vertical.components(separatedBy: "<mtr>").count - 1, 3)
        XCTAssertTrue(try display(#"\begin{CD}A @= B\end{CD}"#).contains(#"minsize="3.0em">=</mo>"#))
        // A final empty row is dropped; \cr also ends a row.
        XCTAssertEqual(try display(#"\begin{CD}A\cr B\\\end{CD}"#).components(separatedBy: "<mtr>").count - 1, 2)
        // Display mode only, and every arrow is complete.
        XCTAssertThrowsError(try MathMLEngine().render(#"\begin{CD}A\end{CD}"#, mode: .inline))
        for tex in [#"\begin{CD}A @>a B\end{CD}"#, #"\begin{CD}A @x B\end{CD}"#, #"\begin{CD}A @>a>b> B"#] {
            XCTAssertThrowsError(try MathMLEngine().render(tex, mode: .display), tex)
        }
    }

    func testEquationNumbersAndTags() throws {
        func display(_ tex: String) throws -> String {
            try MathMLEngine().render(tex, mode: .display).markup
                .replacingOccurrences(of: #" data-[a-z-]+="[^"]*""#, with: "", options: .regularExpression)
        }
        func labels(_ tex: String) throws -> [String] {
            let text = try MathMLEngine().render(tex, mode: .display, options: .init(provenance: true)).markup
            return text.components(separatedBy: #"data-equation-label="true">"#).dropFirst().map {
                String($0[..<$0.range(of: "</mtd>")!.lowerBound])
                    .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            }
        }
        XCTAssertEqual(try labels(#"\begin{align}a&=b\\c&=d\notag\\e&=f\tag*{x}\\g\end{align}"#), ["(1)", "", "x", "(2)"])
        XCTAssertEqual(try labels(#"\begin{gather}a\\b\end{gather}\begin{equation}c\end{equation}"#), ["(1)", "(2)", "(3)"])
        XCTAssertEqual(try labels(#"\begin{alignat}{2}a&=b&c&=d\nonumber\end{alignat}"#), [])
        XCTAssertEqual(try labels(#"E=mc^2\tag{1.2}"#), ["(1.2)"])
        XCTAssertEqual(try labels(#"\begin{aligned}a\tag{x}\\b\end{aligned}"#), ["(x)"])
        XCTAssertEqual(try labels(#"\begin{align*}a\tag{y}\\b\end{align*}"#), ["(y)", ""])
        XCTAssertEqual(try labels(#"\begin{gather}a\\\end{gather}"#), ["(1)"])
        XCTAssertEqual(try labels(#"\begin{equation}a\\b\end{equation}"#), ["(1)"])
        XCTAssertEqual(try display(#"\begin{align*}a&=b\end{align*}"#).contains("100%"), false)
        XCTAssertEqual(try body(#"x\notag\nonumber"#), try body("x"))
        for tex in [#"a\tag{1}"#, #"\begin{align}a\end{align}"#] { XCTAssertThrowsError(try markup(tex), tex) }
        for tex in [#"a\tag{1}\tag{2}"#, #"\begin{align}a\tag1\tag2\end{align}"#, #"\@rowlabel a"#] {
            XCTAssertThrowsError(try display(tex), tex)
        }
    }

    func testMathChoicePicksByStyle() throws {
        XCTAssertEqual(try body(#"a\mathchoice{D}{T}{S}{SS}b"#), try body(#"a{T}b"#))
        XCTAssertEqual(try body(#"\displaystyle\mathchoice{D}{T}{S}{SS}"#), try body(#"\displaystyle{D}"#))
        XCTAssertEqual(try body(#"x^{\mathchoice{D}{T}{S}{SS}}"#), try body(#"x^{{S}}"#))
        XCTAssertEqual(try body(#"x^{y^{\mathchoice{D}{T}{S}{SS}}}"#), try body(#"x^{y^{{SS}}}"#))
        XCTAssertThrowsError(try markup(#"\mathchoice{a}{b}{c}"#))
    }

    func testControlSpacesAreQuarterQuads() throws {
        for tex in [#"a\ b"#, #"a~b"#, #"a\space b"#, #"a\nobreakspace b"#] {
            XCTAssertTrue(try plain(tex).contains(#"<mspace width="0.25em"></mspace>"#), tex)
        }
    }

    func testMacrosExpandToTheirReplacement() throws {
        XCTAssertEqual(try body(#"\N"#), try body(#"\mathbb{N}"#))
        XCTAssertEqual(try body(#"a\implies b"#), try body(#"a\;\Longrightarrow\;b"#))
        XCTAssertEqual(try body(#"\lang x\rang"#), try body(#"\langle x\rangle"#))
        XCTAssertEqual(try body(#"\Darr"#), try body(#"\Downarrow"#))
        XCTAssertTrue(try plain(#"\blue{x}"#).contains(##"mathcolor="#6495ed""##))
    }

    func testArgumentsAndStars() throws {
        XCTAssertEqual(try body(#"\Bra{x}"#), try body(#"\left\langle x\right|"#))
        XCTAssertEqual(try body(#"\hspace{1em}x"#), try body(#"\hskip{1em}x"#))
        XCTAssertThrowsError(try markup(#"\Bra"#))
    }

    func testAuthoredDefinitionsCanUseBuiltins() throws {
        XCTAssertEqual(try body(#"\def\nat{\N}\nat"#), try body(#"\mathbb{N}"#))
    }
}
