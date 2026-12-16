import Foundation
import CoreGraphics
import XCTest
import SwiftMathNative
import SwiftMathModel

/// Macro expansion runs before parsing, and one grammar reads math and text
/// (ADR 0001). These cases once ran on a separate macro route; they now run
/// on the single public profile, on every backend and in MathML.
final class RendererOneRouteTests: XCTestCase {
    private let engine = FormulaRenderer()

    private struct Rendered {
        let result: RenderResult
        var nodes: [NotationNode] { result.nativeLayout?.request.notation.draft.nodes ?? [] }
        var runs: [GlyphRun] {
            (result.nativeLayout?.displayList.operations ?? []).compactMap { if case .glyphs(let run) = $0 { run } else { nil } }
        }
        var textLeaves: [NotationNode] { nodes.filter { $0.textIntent?.leafContent != nil } }
        var text: String {
            nodes.compactMap { $0.textIntent?.leafContent?.logicalText }.joined().replacingOccurrences(of: "\u{00a0}", with: " ")
        }
    }

    private func pdf(_ tex: String, _ backend: MathFont, mode: MathMode = .inline,
                     file: StaticString = #filePath, line: UInt = #line) throws -> Rendered {
        let result = try engine.render(.init(tex: tex, mode: mode, output: .pdf(backend)))
        let document = CGDataProvider(data: result.data as CFData).flatMap(CGPDFDocument.init)
        XCTAssertEqual(document?.numberOfPages, 1, tex, file: file, line: line)
        XCTAssertEqual(result.sourceDocument.text, tex, file: file, line: line)
        return Rendered(result: result)
    }

    private func markup(_ tex: String, mode: MathMode = .inline) throws -> String {
        String(decoding: try engine.render(.init(tex: tex, mode: mode, output: .presentationMathML())).data, as: UTF8.self)
    }

    private func rejects(_ tex: String, budgets: EngineBudgets = .init(), file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try engine.render(.init(tex: tex, output: .presentationMathML(), budgets: budgets)), tex,
                             file: file, line: line) { error in
            XCTAssertEqual((error as? FormulaFailure)?.stage, .source, tex, file: file, line: line)
        }
    }

    private func kaTeXFace(_ name: String) -> FontID { FontID(rawValue: "katex-0.19.0/" + name) }

    // MARK: Text

    /// Precomposed letters in every text style: KaTeX fonts build each from a
    /// base and an accent glyph, OpenType shapes it in the matching text face.
    func testPrecomposedLettersInEveryTextStyle() throws {
        let alphabets = ["ÅåŮůÇçĢģĶķĻļŅņŖŗŞşŢţ", "ìíîïĩĵıȷÍ", "ÌÍÎÏÝýÿĆćĈĉĜĝĤĥĨĴĹĺŃńŔŕŚśŜŝŨũŴŵŶŷŸŹźãñ",
                         "ãñõÃÑÕâêôûÂÊÔÛáéöü", "áéóúÁÉÓÚàèòùÀÈÒÙäëöüÄËÖÜ"]
        for letters in alphabets {
            let cases: [(String, String, OpenTypeTextFace)] = [
                ("\\text{" + letters + "}", "Main-Regular", .regular),
                ("\\textbf{" + letters + "}", "Main-Bold", .bold),
                ("\\textit{" + letters + "}", "Main-Italic", .italic),
                ("\\def\\v{" + letters + "}\\textbf{\\textit{\\v}}", "Main-BoldItalic", .boldItalic),
            ]
            for (tex, kaTeXName, stixFace) in cases {
                for backend in [MathFont.kaTeXFonts, .stixTwo] {
                    let rendered = try pdf(tex, backend)
                    XCTAssertEqual(rendered.text, letters, tex)
                    let face = backend == .kaTeXFonts ? kaTeXFace(kaTeXName) : try stixFace.resource().id
                    XCTAssertTrue(rendered.runs.contains { $0.font == face }, tex)
                    if backend == .kaTeXFonts {
                        for leaf in rendered.textLeaves {
                            let owned = rendered.runs.filter { $0.node == leaf.id }
                            let logical = leaf.textIntent?.leafContent?.logicalText ?? ""
                            let expected = logical == "ı" || logical == "ȷ" ? 1 : 2
                            XCTAssertGreaterThanOrEqual(owned.reduce(0) { $0 + $1.glyphs.count }, expected, tex)
                            XCTAssertTrue(owned.allSatisfy { $0.font == face }, tex)
                        }
                    }
                }
                let xml = try markup(tex)
                for scalar in letters.unicodeScalars { XCTAssertTrue(xml.contains(String(scalar)), xml) }
                if kaTeXName.contains("Bold") { XCTAssertTrue(xml.contains("font-weight:bold"), xml) }
                if kaTeXName.contains("Italic") { XCTAssertTrue(xml.contains("font-style:italic"), xml) }
            }
        }
    }

    /// A ring sits above its base, a cedilla below.
    func testAccentPlacementOnKaTeXFonts() throws {
        let rendered = try pdf(#"\text{Åģ}"#, .kaTeXFonts)
        for (scalar, above) in [("Å", true), ("ģ", false)] {
            let leaf = try XCTUnwrap(rendered.textLeaves.first { $0.textIntent?.leafContent?.logicalText == scalar })
            let glyphs = rendered.runs.filter { $0.node == leaf.id }.flatMap(\.glyphs)
            XCTAssertEqual(glyphs.count, 2)
            if glyphs.count == 2 {
                let offset = glyphs[1].position.y.value - glyphs[0].position.y.value
                if above { XCTAssertGreaterThan(offset, 0) } else { XCTAssertLessThan(offset, 0) }
            }
        }
    }

    /// The pinned Main-Italic advance is physical; the M fallback supplies height.
    func testDotlessItalicMetrics() throws {
        let accented = try pdf(#"\textit{í}"#, .kaTeXFonts)
        XCTAssertEqual(try XCTUnwrap(accented.result.nativeLayout).displayList.metrics.advance.value, 0.307 * 20, accuracy: 0.00001)
        let direct = try XCTUnwrap(try pdf(#"\textit{ı}"#, .kaTeXFonts).result.nativeLayout).displayList.metrics
        XCTAssertEqual(direct.advance.value, 0.307 * 20, accuracy: 0.00001)
        XCTAssertEqual(direct.ascent.value, 0.68333 * 20, accuracy: 0.00001)
    }

    /// Text accent commands draw their mark on every backend. The OpenType
    /// faces may compose letter and mark into one glyph, so the mark shows as
    /// a taller formula than the bare letter.
    func testTextAccentCommandsOnEveryBackend() throws {
        func ascent(_ tex: String, _ backend: MathFont) throws -> Double {
            try XCTUnwrap(try pdf(tex, backend).result.nativeLayout).displayList.metrics.ascent.value
        }
        for tex in [#"\text{\'{a}}"#, #"\text{\"a}"#, #"\text{\r a}"#, #"\text{\v{a}}"#] {
            for backend in tex == #"\text{\'{a}}"# ? [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] : [.kaTeXFonts, .stixTwo] {
                XCTAssertGreaterThan(try ascent(tex, backend), try ascent(#"\text{a}"#, backend) + 0.5, "\(tex) \(backend)")
            }
        }
    }

    /// Text from macros, nested styles and the pinned control-word space rule.
    func testGeneratedAndNestedText() throws {
        let cases = [(#"\text{café}"#, "café"), (#"\text{über}"#, "über"), (#"\def\v{é}\text{caf\v}"#, "café"),
                     (#"x+\text{é ü}"#, "é ü"), (#"\def\t{\text}\t{hi}"#, "hi"), (#"\def\t{\text{hi}}\t"#, "hi"),
                     (#"\textbf{bold}"#, "bold"), (#"\text{a \textit{hi} b}"#, "a hi b"), (#"\def\p{£}\textbf{\p}"#, "£"),
                     (#"\def\f{hi}\text{\f}"#, "hi"), (#"\def\f{hi}x+\text{a \f b}"#, "a hib"),
                     (#"\def\a{hi}\def\b{\a}\text{\b}"#, "hi"), (#"\def\f#1{#1#1}\text{\f{a}}"#, "aa"),
                     (#"\text{\def\f{x}\f}"#, "x"), (#"\text{\TextOrMath{x}{y}}"#, "x")]
        for (tex, expected) in cases {
            for backend in [MathFont.kaTeXFonts, .stixTwo] {
                let rendered = try pdf(tex, backend)
                XCTAssertEqual(rendered.text, expected, tex)
                let fonts = Set(rendered.runs.map(\.font))
                if tex.contains(#"\textbf"#) {
                    XCTAssertTrue(fonts.contains(backend == .kaTeXFonts ? kaTeXFace("Main-Bold") : try OpenTypeTextFace.bold.resource().id), tex)
                }
                if tex.contains(#"\textit"#) {
                    XCTAssertTrue(fonts.contains(backend == .kaTeXFonts ? kaTeXFace("Main-Italic") : try OpenTypeTextFace.italic.resource().id), tex)
                }
            }
            let xml = try markup(tex)
            XCTAssertTrue(xml.contains("<mtext"), xml)
            if tex.contains(#"\textbf"#) { XCTAssertTrue(xml.contains("font-weight:bold"), xml) }
            if tex.contains(#"\textit"#) { XCTAssertTrue(xml.contains("font-style:italic"), xml) }
        }
        // As in KaTeX, any character is text; the native fonts lack these, so
        // an installed font draws them.
        for tex in [#"\text{☃}"#, #"\text{😀}"#] { XCTAssertTrue(try markup(tex).contains("<mtext"), tex) }
        rejects(#"\text{\unknown}"#)
        rejects(#"\def\f{\f}\text{\f}"#, budgets: .init(expansionSteps: 8))
        XCTAssertNoThrow(try markup(#"\text{ok}"#))
    }

    /// OpenType draws STIX Two Math with the twelve text faces when text is present.
    func testOpenTypeTextUsesTheMathAndTextFaces() throws {
        let math = try pdf(#"\underbrace{x_1+\cdots+x_n}_{S}"#, .stixTwo, mode: .display)
        XCTAssertEqual(math.result.fontResources.first?.binarySHA256.hex, "3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c")
        let text = try pdf(#"\overbrace{a+\cdots+a}^{n\text{ terms}}"#, .stixTwo, mode: .display)
        XCTAssertEqual(text.result.fontResources.count, 1 + OpenTypeMathFace.stixTwo.textFaces.count)
    }

    // MARK: Math

    /// Structure, delimiters and limits from authored source and from macros.
    func testStructuresFromSourceAndFromMacros() throws {
        let cases: [(String, [String])] = [
            (#"\big{(}"#, ["<mo"]), (#"\Bigl{\lbrace}x\Bigr{\rbrace}"#, ["<mo"]), (#"\def\d{(}\big{\d}"#, ["<mo"]),
            (#"\def\f{\big{(}}\f"#, ["<mo"]), (#"\big{ ( }+\text{hi}"#, ["<mo", "<mtext"]),
            (#"\left(x+\text{hi}\right)"#, ["<mtext"]), (#"\begin{matrix}a&\text{hi}\\b&c\end{matrix}"#, ["<mtext"]),
            (#"\sum_{i}^{n}i+\text{terms}"#, ["<mtext"]), (#"\hat{x}+\text{hi}"#, ["<mtext"]),
            (#"\sum\limits_{i}^{n}i"#, ["<munderover"]), (#"\sum\nolimits_{i}^{n}i"#, ["<msubsup"]),
            (#"\def\op{\sum\limits}\op_{i}^{n}i"#, ["<munderover"]),
            (#"\bigl(x\bigr)"#, []), (#"\widehat{abc}"#, []), (#"\widetilde{xy}"#, []), (#"\underline{xy}"#, []),
            (#"\begin{matrix}a&b\\c\end{matrix}"#, []), (#"\begin{matrix}a&\\&d\end{matrix}"#, []),
            (#"\begin{pmatrix}a&b\\c&d\end{pmatrix}"#, []), (#"\begin{bmatrix}x&\text{hi}\\y&z\end{bmatrix}"#, []),
            (#"\begin{cases}x&y\\a&b\end{cases}"#, []), (#"\begin{array}{lr}a&b\\c&d\end{array}"#, []),
            (#"\def\m{\begin{pmatrix}a&b\\c&d\end{pmatrix}}\m"#, []),
            (#"\sum_{i=1}^{n}i"#, []), (#"\left(x+y\right)"#, []), (#"\hat{x}"#, []),
            (#"\def\f{\sum_{i=1}^{n}i}\f"#, []), (#"\def\f{\left(x+y\right)}\f"#, []),
            (#"\def\f{\begin{matrix}a&b\\c&d\end{matrix}}\f"#, []), (#"\def\f{\hat{x}}\f"#, []), (#"\def\f{\sum_{i}}\f"#, []),
        ]
        for (tex, expected) in cases {
            for backend in [MathFont.kaTeXFonts, .stixTwo] { _ = try pdf(tex, backend) }
            let xml = try markup(tex)
            XCTAssertTrue(xml.contains("<math"), xml)
            for fragment in expected { XCTAssertTrue(xml.contains(fragment), "\(tex): \(xml)") }
        }
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] { _ = try pdf(#"\overrightarrow{xy}"#, backend) }
        for tex in [#"\big{}"#, #"\big{ab}"#, #"\big{{(}}"#, #"\big{("#] { rejects(tex) }
        rejects(#"\big{(}"#, budgets: .init(tokens: 1))
    }

    /// The lab expressions in both modes, with braces, dots and text.
    func testLabExpressionsInBothModes() throws {
        for tex in [#"\underbrace{x_1+\cdots+x_n}_{S}"#, #"\overbrace{a+\cdots+a}^{n\text{ terms}}"#] {
            for mode in [MathMode.inline, .display] {
                for backend in [MathFont.kaTeXFonts, .stixTwo] { _ = try pdf(tex, backend, mode: mode) }
                let xml = try markup(tex, mode: mode)
                XCTAssertTrue(xml.contains("<munder") || xml.contains("<mover"), xml)
                XCTAssertTrue(xml.contains("⋯"), xml)
                if tex.contains(#"\text"#) { XCTAssertTrue(xml.contains("terms"), xml) }
            }
        }
        // As in KaTeX, dots before punctuation take a thin space.
        XCTAssertNoThrow(try markup(#"\cdots,"#))
        XCTAssertNoThrow(try markup("x"))
    }

    // MARK: Relations

    func testNegatedRelationsFromSourceAndFromMacros() throws {
        let cases: [(String, String)] = [
            (#"x\neq y"#, "≠"), (#"x\ne y"#, "≠"), ("x≠y", "≠"), (#"x\notin A"#, "∉"), ("x∉A", "∉"),
            (#"\def\f{\neq}x\f y"#, "≠"), (#"\def\f{\notin}x\f A"#, "∉"), (#"\def\f{\ne}x\f y"#, "≠"),
            (#"\def\f{≠}x\f y"#, "≠"), (#"\def\f{∉}x\f A"#, "∉"), (#"\def\f{\neq}\def\g{\f}x\g y"#, "≠"),
            (#"\def\f#1{#1}x\f{\notin}A"#, "∉"),
        ]
        for (tex, expected) in cases {
            for backend in [MathFont.kaTeXFonts, .stixTwo] {
                let rendered = try pdf(tex, backend)
                XCTAssertTrue(rendered.nodes.contains { $0.negatedRelationIntent != nil }, tex)
            }
            XCTAssertTrue(try markup(tex).contains(expected), tex)
        }
    }

    /// A definition is local to its group; a user definition wins over the builtin.
    func testUserDefinitionsAreScoped() throws {
        let scoped = try markup(#"{\def\neq{x}\neq}\neq"#)
        XCTAssertTrue(scoped.contains(">x</mi>") && scoped.contains("≠"), scoped)
        XCTAssertFalse(try markup(#"\def\neq{x}\neq"#).contains("≠"))
        rejects(#"\def\f{\f}\f"#)
        XCTAssertTrue(try markup(#"\def\f{\neq}x\f y"#).contains("≠"))
    }

    // MARK: Spacing and delimiters

    func testExplicitSpacesWidenTheFormula() throws {
        let sources = [#"x\,y"#, #"x\thinspace y"#, #"x\:y"#, #"x\>y"#, #"x\medspace y"#, #"x\;y"#, #"x\thickspace y"#,
                       #"x\enspace y"#, #"x\enskip y"#, #"x\quad y"#, #"x\qquad y"#, #"\def\s{\quad}x\s y"#,
                       #"x=1\quad\text{for }n>0"#, #"n>0\quad\text{and}\quad x\in A"#, #"x\quad\langle a\rangle"#]
        for tex in sources {
            for backend in [MathFont.kaTeXFonts, .stixTwo] { _ = try pdf(tex, backend) }
            XCTAssertTrue(try markup(tex).contains("mspace"), tex)
        }
        for backend in [MathFont.kaTeXFonts, .stixTwo] {
            let plain = try XCTUnwrap(try pdf("xy", backend).result.nativeLayout).displayList.metrics.advance.value
            let spaced = try XCTUnwrap(try pdf(#"x\quad y"#, backend).result.nativeLayout).displayList.metrics.advance.value
            XCTAssertGreaterThan(spaced, plain)
        }
    }

    func testAngleDelimiters() throws {
        for tex in [#"\langle a+b\rangle+(x_i)+[y^2]+|z|"#, "⟨a⟩"] {
            for backend in [MathFont.kaTeXFonts, .stixTwo] { _ = try pdf(tex, backend, mode: .display) }
            let xml = try markup(tex, mode: .display)
            XCTAssertTrue(xml.contains("⟨") && xml.contains("⟩"), xml)
        }
    }
}
