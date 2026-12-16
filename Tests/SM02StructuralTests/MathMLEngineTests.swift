import XCTest
import SwiftMathCatalog
import SwiftMathMathML
import SwiftMathML

/// The single public profile: every internal route in a fixed order.
final class MathMLEngineTests: XCTestCase {
    private func standardRoute(_ tex: String, mode: MathMode) throws -> (StructuralEngine, CompileRequest) {
        let registry = try RegistrySnapshot.everydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle)
        let source = SourceDocument(key: .init(documentID: "mathml", revision: 0), text: tex, profile: .katex0191)
        return (engine, try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: mode))
    }

    /// A formula that renders reports nothing: the exporter's notes about its
    /// internal targets are not about the formula.
    func testARenderedFormulaHasNoDiagnostics() throws {
        for tex in [#"x^2"#, #"\acute{x}"#, #"\begin{align}a&=b\\c&=d\end{align}"#, #"\cfrac{1}{x}"#, #"a\iff b"#] {
            XCTAssertEqual(try MathMLEngine().render(tex, mode: .display).diagnostics, [], tex)
        }
        let failed = try MathMLEngine().render(#"\frac{1"#, options: .init(throwOnError: false))
        XCTAssertEqual(failed.diagnostics.map(\.code), [.invalidSyntax])
    }

    func testAnInvalidRequestSaysWhyInWords() {
        XCTAssertThrowsError(try MathMLEngine().render("x", budgets: .init(depth: 0))) {
            XCTAssertEqual(($0 as? FormulaFailure)?.message, "Budgets must be positive")
        }
    }

    func testStandardSourceMatchesTheStandardRoute() throws {
        let tex = #"x^2+\frac{1}{\sqrt{x}}"#
        for mode in [MathMode.inline, .display] {
            let document = try MathMLEngine().render(tex, mode: mode)
            XCTAssertTrue(document.markup.contains("<math"))
            XCTAssertTrue(document.markup.contains("<mfrac"))
            XCTAssertTrue(document.markup.contains("<msqrt"))
            XCTAssertFalse(document.stylesheet.isEmpty)

            let (engine, request) = try standardRoute(tex, mode: mode)
            guard case .compiled(let notation) = try engine.compile(request),
                  case .exported(let bundle) = try engine.export(notation, target: .presentation) else {
                return XCTFail("standard route rejected an ordinary source")
            }
            XCTAssertEqual(document.markup, CoreExporter.slim(bundle.markup))
            XCTAssertEqual(try MathMLEngine().render(tex, mode: mode, provenance: true).markup, bundle.markup)
            XCTAssertEqual(document.stylesheet, bundle.css)
        }
    }

    /// The default markup carries only what browsers and the stylesheet
    /// read; provenance brings back the source span of every element.
    func testDefaultMarkupIsSlimAndProvenanceIsOptIn() throws {
        let slim = try MathMLEngine().render("x^2").markup
        XCTAssertEqual(slim, #"<math xmlns="http://www.w3.org/1998/Math/MathML" display="inline" "#
            + #"class="swiftmath"><semantics><msup><mi>x</mi><mn>2</mn></msup>"#
            + #"<annotation encoding="application/x-tex">x^2</annotation></semantics></math>"#)
        let full = try MathMLEngine().render("x^2", provenance: true).markup
        XCTAssertTrue(full.contains(" data-origin=") && full.contains(" data-node="))
        XCTAssertFalse(full.contains("rhoe"))
        // A source that spells an attribute keeps it as text: quotes are escaped.
        let text = try MathMLEngine().render(#"\text{ data-x="1"}"#).markup
        XCTAssertTrue(text.contains("data-x=&quot;1&quot;"), text)
        let rules = try MathMLEngine().render(#"\begin{array}{|c|}\hline a\\\hline\end{array}"#).markup
        XCTAssertTrue(rules.contains(#"<mtd style="text-align:center" data-swiftmath-rule-top="solid""#), rules)
    }

    // Macro expansion runs before parsing, so the one grammar reads the
    // expanded tokens of an authored definition.
    func testAuthoredMacroExpandsBeforeTheOneGrammar() throws {
        let tex = #"\def\f#1{#1+#1}\f{x}"#
        let (engine, request) = try standardRoute(tex, mode: .inline)
        guard case .compiled = try engine.compile(request) else {
            return XCTFail("the one grammar rejected an expanded definition")
        }
        let document = try MathMLEngine().render(tex)
        XCTAssertTrue(document.markup.contains("<math"))
        XCTAssertTrue(document.markup.contains(">x</mi>"))
    }

    // Expansion can reorder tokens; their source ranges must still run forwards.
    func testReorderedExpansionKeepsValidSourceRanges() throws {
        for tex in [#"\def\f#1,#2;{#2+#1}\f a,b;"#, #"\def\x{a}\expandafter\frac\x b"#, #"\def\sqr#1{#1^2}\sqr{y}"#] {
            XCTAssertTrue(try MathMLEngine().render(tex).markup.contains("<math"), tex)
        }
        XCTAssertThrowsError(try MathMLEngine().render(#"\def\f{\f}\f"#)) { error in
            XCTAssertFalse((error as? FormulaFailure)?.diagnostics.isEmpty ?? true)
        }
    }

    /// A macro whose body is a formula renders as the formula itself. Only the
    /// source positions differ, so they are left out of the comparison.
    func testMacroWrappedFormulaRendersLikeTheFormula() throws {
        func shape(_ markup: String) -> String {
            var text = markup.replacingOccurrences(of: #"<annotation[^>]*>.*?</annotation>"#, with: "", options: .regularExpression)
            for pattern in [#" data-(origin|node|row-distance-origin)="[^"]*""#, #"&quot;spans&quot;:\[.*?\]"#] {
                text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
            }
            return text
        }
        for tex in [#"{a \over b}"#, #"{n \choose k}"#, #"\plim_{x}"#, #"\sum\limits_{i}^{n}i"#, #"\cfrac{x}{y}"#,
                    #"\begin{array}{l|r}a&b\\[1em]c&d\end{array}"#, #"\begin{matrix}a&b\\ \hline c&d\end{matrix}"#,
                    #"\begin{array}{c|c}a&b\\[4pt]\hline c&d\end{array}"#] {
            let plain = try MathMLEngine().render(tex).markup
            let wrapped = try MathMLEngine().render(#"\def\zz{"# + tex + #"}\zz"#).markup
            XCTAssertEqual(shape(wrapped), shape(plain), tex)
        }
    }

    func testTextIsPartOfTheOneGrammarInBothModes() throws {
        let tex = #"\text{\'{a}}"#
        let (engine, request) = try standardRoute(tex, mode: .inline)
        guard case .compiled = try engine.compile(request) else {
            return XCTFail("the one grammar rejected text")
        }
        let document = try MathMLEngine().render(tex)
        XCTAssertTrue(document.markup.contains("<math"))
        XCTAssertTrue(document.markup.contains("<mover"), document.markup)
        XCTAssertTrue(document.markup.contains("ˊ"), document.markup)
        XCTAssertTrue(try MathMLEngine().render(tex, mode: .display).markup.contains("ˊ"))
    }

    // Until WP1 the standard route refused row distances outside the display
    // environments, and the public profile fell back to a shared macro route
    // that printed "[2pt]" as text in the next cell. The standard route now
    // carries the distance, so the fallback must not be reached.
    func testRowDistanceIsAGapOnTheStandardRoute() throws {
        let tex = #"\begin{array}{lc}a&b\\[2pt]c&d\end{array}"#
        let (engine, request) = try standardRoute(tex, mode: .display)
        guard case .compiled(let notation) = try engine.compile(request),
              case .exported(let bundle) = try engine.export(notation, target: .presentation) else {
            return XCTFail("standard route no longer exports a row distance")
        }
        let document = try MathMLEngine().render(tex, mode: .display)
        XCTAssertEqual(document.markup, CoreExporter.slim(bundle.markup))
        XCTAssertTrue(document.markup.contains(#"class="swiftmath-gap-rows""#))
        XCTAssertTrue(try MathMLEngine().render(tex, mode: .display, provenance: true).markup.contains(#"data-row-distance-origin"#))
        XCTAssertFalse(document.markup.contains(">p</mi>"), "the distance must not be printed as text")
        XCTAssertTrue(document.stylesheet.contains("mtable.swiftmath-gap-rows > mtr > mtd"))
    }

    // KaTeX's row model: struts 0.84em/0.36em x arraystretch, \jot only in the
    // alignment environments, positive distances deepen the row.
    func testRowDistanceFollowsTheEnvironmentRowModel() throws {
        func struts(_ tex: String) throws -> [String] {
            let markup = try MathMLEngine().render(tex, mode: .display).markup
            // One entry per cell: the row adjustment, then the strut's height and depth.
            return markup.components(separatedBy: "<mpadded ").dropFirst().map {
                String($0.prefix(while: { $0 != ">" })) + " " + ($0.components(separatedBy: "<mspace ").dropFirst().first.map { String($0.prefix(while: { $0 != ">" })) } ?? "")
            }
        }
        let matrix = try struts(#"\begin{matrix}a\\[1em]b\end{matrix}"#)
        XCTAssertEqual(matrix.count, 2)
        XCTAssertTrue(matrix[0].contains(#"depth="+0em""#) && matrix[0].contains(#"height="0.84em" depth="1.36em""#), matrix[0])
        XCTAssertTrue(matrix[1].contains(#"height="0.84em" depth="0.36em""#), matrix[1])
        let cases = try struts(#"\begin{cases}a\\[-1pt]b\end{cases}"#)
        XCTAssertTrue(cases[0].contains(#"depth="-0.1em""#) && cases[0].contains(#"height="1.008em" depth="0.432em""#), cases[0])
        let gathered = try struts(#"\begin{gathered}a\\[1pt]b\end{gathered}"#)
        XCTAssertTrue(gathered[0].contains(#"depth="+0.3em""#), gathered[0])
    }

    func testNegativeSpaceIsANegativeMargin() throws {
        for (tex, mu, width) in [(#"a\!b"#, -3, "0.166666666667em"), (#"a\negmedspace b"#, -4, "0.222222222222em"),
                                 (#"a\negthickspace b"#, -5, "0.277777777778em"), (#"x_{a\!b}"#, -3, "0.195166666667em")] {
            let markup = try MathMLEngine().render(tex).markup
            XCTAssertTrue(markup.contains(#"width="0em" style="margin-inline-start:-\#(width)""#), tex)
            XCTAssertTrue(try MathMLEngine().render(tex, provenance: true).markup.contains(#"data-tex-mu="\#(mu)""#), tex)
        }
    }

    func testTwoSolidRulesOnOneBoundaryAreADoubleRule() throws {
        let columns = try MathMLEngine().render(#"\begin{array}{l||c}a&b\end{array}"#, mode: .display)
        XCTAssertTrue(columns.markup.contains(#"data-swiftmath-rule-left="double""#))
        XCTAssertTrue(columns.stylesheet.contains(#"[data-swiftmath-rule-left="double"] { border-left: 0.24em double currentColor; }"#))
        let rows = try MathMLEngine().render(#"\begin{matrix}a\\\hline\hline b\end{matrix}"#, mode: .display)
        XCTAssertTrue(rows.markup.contains(#"data-swiftmath-rule-top="double""#))
        // Three rules keep the first rule's style, as in KaTeX's own MathML.
        let triple = try MathMLEngine().render(#"\begin{array}{l|||c}a&b\end{array}"#, mode: .display)
        XCTAssertTrue(triple.markup.contains(#"data-swiftmath-rule-left="solid""#))
        // Documents without these carriers keep the earlier stylesheet bytes.
        let plain = try MathMLEngine().render(#"\begin{array}{l|c}a&b\end{array}"#, mode: .display)
        XCTAssertFalse(plain.stylesheet.contains("double"))
        XCTAssertFalse(plain.stylesheet.contains("swiftmath-gap-rows"))
    }

    func testSourceRejectedByBothGrammarsReportsBoth() {
        XCTAssertThrowsError(try MathMLEngine().render(#"\frac{"#)) { error in
            guard let failure = error as? FormulaFailure else { return XCTFail("unexpected error \(error)") }
            XCTAssertEqual(failure.stage, .source)
            XCTAssertFalse(failure.diagnostics.isEmpty)
        }
    }

    func testFailureReadsAsItsMessage() {
        XCTAssertThrowsError(try MathMLEngine().render(#"\frac{a"#)) { error in
            guard let failure = error as? FormulaFailure else { return XCTFail("unexpected error \(error)") }
            XCTAssertEqual(failure.errorDescription, failure.message)
            XCTAssertEqual(failure.localizedDescription, failure.message)
            XCTAssertEqual(String(describing: failure), failure.message)
        }
    }

    /// Options and budgets fail with the same type as a rejected source, so
    /// one catch handles every engine.
    func testEveryFailureIsAFormulaFailure() throws {
        XCTAssertThrowsError(try MathMLEngine().render("x", budgets: .init(tokens: 0))) { error in
            XCTAssertEqual((error as? FormulaFailure)?.stage, .request)
        }
        XCTAssertThrowsError(try RenderOptions(errorColor: "red").validate()) { error in
            XCTAssertEqual((error as? FormulaFailure)?.stage, .request)
        }
        XCTAssertThrowsError(try MathMLEngine().render(#"\frac{a}{"#)) { error in
            XCTAssertEqual((error as? FormulaFailure)?.stage, .source)
            XCTAssertFalse((error as? FormulaFailure)?.diagnostics.isEmpty ?? true)
        }
    }

    /// A diagnostic's UTF-8 span converts to a string range and to UTF-16
    /// offsets, also after characters outside ASCII and the BMP.
    func testSourceSpansConvertToStringAndUTF16Ranges() throws {
        let tex = #"\text{é𝔸}+\nope"#
        let failure = try XCTUnwrap({ () -> FormulaFailure? in
            do { _ = try MathMLEngine().render(tex); return nil } catch { return error as? FormulaFailure }
        }())
        let span = try XCTUnwrap(failure.diagnostics.first?.spans.first)
        let range = try XCTUnwrap(span.range(in: tex))
        XCTAssertEqual(String(tex[range]), #"\nope"#)
        XCTAssertEqual(span.utf16Range(in: tex), 11..<16)
        XCTAssertNil(span.range(in: "x"))
    }
}

