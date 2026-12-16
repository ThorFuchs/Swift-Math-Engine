import Foundation
import XCTest
import SwiftMathNative

/// The public FormulaRenderer on Linux, used as a client would use it.
final class FormulaRendererLinuxTests: XCTestCase {
    func testEveryOutputOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            for source in [#"\frac{a}{b}+\sqrt{x^2}"#, #"\text{area } \pi r^2"#] {
                let svg = try engine.render(.init(tex: source, output: .svg(backend)))
                XCTAssertEqual(svg.mediaType, "image/svg+xml")
                XCTAssertTrue(String(decoding: svg.data, as: UTF8.self).hasPrefix("<svg"))
                XCTAssertEqual(svg.font, backend)
                let png = try engine.render(.init(tex: source, mode: .display, output: .png(backend, pixelsPerPoint: 2),
                                                  background: .init(red: 1, green: 1, blue: 1)))
                XCTAssertEqual(png.mediaType, "image/png")
                XCTAssertEqual(Array(png.data.prefix(4)), [0x89, 0x50, 0x4e, 0x47])
                let viewport = try XCTUnwrap(png.viewport)
                XCTAssertEqual(viewport.pixelWidth, Int(ceil(viewport.width * 2)))
                XCTAssertGreaterThan(viewport.baselineX, 0)
                let pdf = try engine.render(.init(tex: source, output: .pdf(backend)))
                XCTAssertEqual(String(decoding: pdf.data.prefix(5), as: UTF8.self), "%PDF-")
                XCTAssertNotNil(pdf.metrics)
            }
        }
    }

    func testTextCharactersTheFontsLackUseAnInstalledFont() throws {
        // CI installs DejaVu, which has Cyrillic and the euro sign.
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            for source in [#"\text{Жук} = 5€"#, #"\textbf{Ж}"#] {
                let drawn = try FormulaRenderer().render(.init(tex: source, output: .svg(backend)))
                XCTAssertGreaterThan(try XCTUnwrap(drawn.metrics).advance.value, 0, source)
                XCTAssertThrowsError(try FormulaRenderer(textFallback: .disabled).render(.init(tex: source, output: .svg(backend)))) { error in
                    let failure = error as? FormulaFailure
                    XCTAssertEqual(failure?.stage, .layout, "\(backend) \(source)")
                    let text = (failure?.message ?? "") + (failure?.diagnostics.map(\.message).joined() ?? "")
                    XCTAssertTrue(text.contains("no glyph") || text.contains("no text glyph"), text)
                }
            }
        }
    }

    func testCenteredDotsBeforePunctuationOnEveryBackend() throws {
        // KaTeX adds a thin space after \cdots before punctuation and closers.
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            let dots = try engine.render(.init(tex: #"a_1,\cdots,a_n"#, output: .svg(backend)))
            let spaced = try engine.render(.init(tex: #"a_1,\cdots\,,a_n"#, output: .svg(backend)))
            XCTAssertEqual(dots.metrics, spaced.metrics, "\(backend)")
            XCTAssertNoThrow(try engine.render(.init(tex: #"\left(x_1,\cdots,x_n\right)"#, output: .png(backend, pixelsPerPoint: 1))))
        }
    }

    func testSizingScalesTheTextSizeOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func advance(_ tex: String) throws -> Double {
                try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics).advance.value
            }
            let normal = try advance("x")
            XCTAssertEqual(try advance(#"\Huge x"#) / normal, 2.488, accuracy: 1e-9, "\(backend)")
            XCTAssertEqual(try advance(#"\tiny x"#) / normal, 0.5, accuracy: 1e-9, "\(backend)")
        }
    }

    func testBoxCommandsChangeMeasuresNotDrawing() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func metrics(_ tex: String) throws -> FormulaMetrics {
                try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics)
            }
            let y = try metrics("y")
            XCTAssertEqual(try metrics(#"\phantom{y}"#).advance, y.advance, "\(backend)")
            XCTAssertEqual(try metrics(#"\mathrlap{y}"#).advance.value, 0, "\(backend)")
            XCTAssertEqual(try metrics(#"\vphantom{y}"#).advance.value, 0, "\(backend)")
            XCTAssertEqual(try metrics(#"\vphantom{y}"#).descent, y.descent, "\(backend)")
            XCTAssertEqual(try metrics(#"\smash[b]{y}"#).descent.value, 0, "\(backend)")
            XCTAssertEqual(try metrics(#"\smash[b]{y}"#).ascent, y.ascent, "\(backend)")
            // A smashed body is still drawn and still bounds the ink.
            XCTAssertEqual(try metrics(#"\smash{y}"#).inkBounds, y.inkBounds, "\(backend)")
            XCTAssertEqual(try metrics(#"\hphantom{y}"#).advance, y.advance, "\(backend)")
            XCTAssertEqual(try metrics(#"\hphantom{y}"#).ascent.value, 0, "\(backend)")
            // A phantom keeps its atoms' spacing: an invisible binary operator.
            XCTAssertEqual(try metrics(#"a\phantom{+}b"#).advance, try metrics("a+b").advance, "\(backend)")
        }
    }

    func testColorsPaintOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func svg(_ tex: String) throws -> String {
                String(decoding: try engine.render(.init(tex: tex, output: .svg(backend))).data, as: UTF8.self)
            }
            let red = #"fill="rgb(100.0%,0%,0%)""#
            XCTAssertTrue(try svg(#"a+\color{red}\frac{b}{\sqrt{c}}"#).contains(red), "\(backend)")
            XCTAssertTrue(try svg(##"\textcolor{#ff0000}{x}"##).contains(red), "\(backend)")
            // An unknown name keeps the caller's foreground, as CSS ignores it.
            XCTAssertEqual(try svg(#"\color{x} y"#), try svg("y"), "\(backend)")
            // A color does not move anything.
            XCTAssertEqual(try engine.render(.init(tex: #"a+\color{red}b"#, output: .pdf(backend))).metrics,
                           try engine.render(.init(tex: "a+b", output: .pdf(backend))).metrics, "\(backend)")
        }
    }

    func testFrameBoxesOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func svg(_ tex: String) throws -> String {
                String(decoding: try engine.render(.init(tex: tex, output: .svg(backend))).data, as: UTF8.self)
            }
            // The background is drawn before, so under, the body's glyphs.
            let colorbox = try svg(#"\colorbox{yellow}{x}"#)
            let fill = try XCTUnwrap(colorbox.range(of: #"fill="rgb(100.0%,100.0%,0%)""#), "\(backend)")
            let glyph = try XCTUnwrap(colorbox.range(of: "<path"), "\(backend)")
            XCTAssertLessThan(fill.lowerBound, glyph.lowerBound, "\(backend)")
            // fboxsep pads 0.3em on each side: 12pt wider at 20pt.
            let plain = try XCTUnwrap(engine.render(.init(tex: #"\text{x}"#, output: .pdf(backend))).metrics)
            for tex in [#"\colorbox{yellow}{x}"#, #"\fbox{x}"#] {
                let framed = try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics)
                XCTAssertEqual(framed.advance.value - plain.advance.value, 12, accuracy: 1e-6, "\(backend) \(tex)")
            }
            // \fcolorbox paints its own border; \fbox keeps the current color.
            XCTAssertTrue(try svg(#"\fcolorbox{red}{white}{x}"#).contains(#"fill="rgb(100.0%,0%,0%)""#), "\(backend)")
            XCTAssertTrue(try svg(#"\color{red}\fbox{x}"#).contains(#"fill="rgb(100.0%,0%,0%)""#), "\(backend)")
            XCTAssertNoThrow(try svg(#"\boxed{\frac{a}{b}}+x_{\fbox{s}}"#), "\(backend)")
        }
    }

    func testEncloseNotationsOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func metrics(_ tex: String) throws -> FormulaMetrics {
                try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics)
            }
            func paths(_ tex: String) throws -> Int {
                String(decoding: try engine.render(.init(tex: tex, output: .svg(backend))).data, as: UTF8.self)
                    .components(separatedBy: "<path").count - 1
            }
            // \cancel's strokes do not move or measure anything.
            let plain = try metrics("x+y")
            for tex in [#"\cancel{x+y}"#, #"\bcancel{x+y}"#, #"\xcancel{x+y}"#] {
                let struck = try metrics(tex)
                XCTAssertEqual(struck.advance, plain.advance, "\(backend) \(tex)")
                XCTAssertEqual(struck.ascent, plain.ascent, "\(backend) \(tex)")
                XCTAssertEqual(struck.descent, plain.descent, "\(backend) \(tex)")
            }
            XCTAssertEqual(try paths(#"\cancel{x}"#), try paths("x") + 1, "\(backend)")
            XCTAssertEqual(try paths(#"\xcancel{x}"#), try paths("x") + 2, "\(backend)")
            XCTAssertEqual(try metrics(#"\sout{x}"#).advance, try metrics("x").advance, "\(backend)")
            // \phase pads the body by half its angle plus the line weight.
            XCTAssertGreaterThan(try metrics(#"\phase{x}"#).advance.value, try metrics("x").advance.value, "\(backend)")
            XCTAssertNoThrow(try metrics(#"a_{\angl{n}}+x^{\cancel{2}}"#), "\(backend)")
        }
    }

    func testExtensibleArrowsOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func metrics(_ tex: String) throws -> FormulaMetrics {
                try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics)
            }
            // An empty arrow has its minimum width: 1.469em at 20pt.
            XCTAssertEqual(try metrics(#"\xrightarrow{}"#).advance.value, 1.469 * 20, accuracy: 1e-6, "\(backend)")
            // A long label widens it, padded 0.5em on either side.
            let short = try metrics(#"\xrightarrow{a}"#).advance.value
            let long = try metrics(#"\xrightarrow{abcdefgh}"#).advance.value
            XCTAssertGreaterThan(long, short, "\(backend)")
            // A lower label hangs below the baseline.
            XCTAssertGreaterThan(try metrics(#"\xrightarrow[b]{a}"#).descent.value, try metrics(#"\xrightarrow{a}"#).descent.value, "\(backend)")
            let red = String(decoding: try engine.render(.init(tex: #"\color{red}\xmapsto{x}"#, output: .svg(backend))).data, as: UTF8.self)
            XCTAssertTrue(red.contains(#"fill="rgb(100.0%,0%,0%)""#), "\(backend)")
            for arrow in ["xleftrightarrow", "xLeftrightarrow", "xhookleftarrow", "xrightleftharpoons", "xtofrom", "xleftequilibrium"] {
                XCTAssertNoThrow(try metrics("a\\" + arrow + "[b]{c}d"), "\(backend) \(arrow)")
            }
        }
    }

    func testStackedScriptsOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func metrics(_ tex: String) throws -> FormulaMetrics {
                try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics)
            }
            // The script goes above or below; the classes space the neighbours.
            XCTAssertGreaterThan(try metrics(#"\overset{a}{x}"#).ascent.value, try metrics("x").ascent.value, "\(backend)")
            XCTAssertGreaterThan(try metrics(#"\underset{a}{x}"#).descent.value, try metrics("x").descent.value, "\(backend)")
            XCTAssertEqual(try metrics(#"a\overset{c}{y}b"#).advance.value,
                           try metrics(#"a\overset{c}{y}"#).advance.value + (try metrics("b").advance.value), accuracy: 1e-6, "\(backend)")
            XCTAssertGreaterThan(try metrics(#"a\stackrel{c}{y}b"#).advance.value, try metrics(#"a\overset{c}{y}b"#).advance.value, "\(backend)")
        }
    }

    func testMathClassesOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func width(_ tex: String) throws -> Double {
                try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics).advance.value
            }
            let plain = try width("axb")
            XCTAssertGreaterThan(try width(#"a\mathbin{x}b"#), plain, "\(backend)")
            XCTAssertGreaterThan(try width(#"a\mathrel{x}b"#), try width(#"a\mathbin{x}b"#), "\(backend)")
            XCTAssertEqual(try width(#"a\mathord{x}b"#), plain, accuracy: 1e-6, "\(backend)")
            XCTAssertEqual(try width(#"a\@binrel{=}{x}b"#), try width(#"a\mathrel{x}b"#), accuracy: 1e-6, "\(backend)")
            XCTAssertGreaterThan(try width("n!"), try width("n"), "\(backend)")
            XCTAssertGreaterThan(try width("a?"), try width("a"), "\(backend)")
        }
    }

    func testKernsAndBuiltinMacrosOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func width(_ tex: String) throws -> Double {
                try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics).advance.value
            }
            // 1em at the default 20pt size; a negative kern pulls back.
            XCTAssertEqual(try width(#"a\kern1em b"#) - (try width("ab")), 20, accuracy: 1e-6, "\(backend)")
            XCTAssertLessThan(try width(#"a\mkern-6mu b"#), try width("ab"), "\(backend)")
            XCTAssertEqual(try width(#"\N"#), try width(#"\mathbb{N}"#), accuracy: 1e-6, "\(backend)")
            let rule = try XCTUnwrap(engine.render(.init(tex: #"\rule[-0.5em]{2em}{1em}"#, output: .pdf(backend))).metrics)
            XCTAssertEqual(rule.advance.value, 40, accuracy: 1e-6, "\(backend)")
            XCTAssertEqual(rule.ascent.value, 10, accuracy: 1e-6, "\(backend)")
            XCTAssertEqual(rule.descent.value, 10, accuracy: 1e-6, "\(backend)")
            XCTAssertEqual(try width(#"a\coloneqq b"#), try width(#"a\mathrel{\vcentcolon\mathrel{\mkern-1.2mu}=}b"#), accuracy: 1e-6, "\(backend)")
        }
    }

    func testRaisedCenteredAndShadowedBoxesOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func metrics(_ tex: String) throws -> FormulaMetrics {
                try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics)
            }
            // 1em at the default 20pt size lifts the text, its width unchanged.
            let raised = try metrics(#"\raisebox{1em}{x}"#), plain = try metrics(#"\hbox{x}"#)
            XCTAssertEqual(raised.ascent.value - plain.ascent.value, 20, accuracy: 1e-6, "\(backend)")
            XCTAssertEqual(raised.advance.value, plain.advance.value, accuracy: 1e-6, "\(backend)")
            // Centered on the axis: height minus depth is twice the axis height, whatever the body.
            let tall = try metrics(#"\vcenter{\frac{\frac a b}c}"#), small = try metrics(#"\vcenter{\frac a{\frac b c}}"#)
            XCTAssertEqual(tall.ascent.value - tall.descent.value, small.ascent.value - small.descent.value, accuracy: 1e-6, "\(backend)")
            XCTAssertEqual(try metrics(#"\pmb{\mu}"#).advance.value, try metrics(#"\mu"#).advance.value, accuracy: 1e-6, "\(backend)")
            XCTAssertEqual(try metrics(#"a\pmb{=}b"#).advance.value, try metrics("a=b").advance.value, accuracy: 1e-6, "\(backend)")
        }
    }

    func testStyledUnicodeLettersInTextOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func width(_ tex: String) throws -> Double {
                try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics).advance.value
            }
            // In text, a styled Unicode letter is the same glyph as in math.
            XCTAssertEqual(try width(#"\text{𝔄}"#), try width("𝔄"), accuracy: 1e-6, "\(backend)")
            XCTAssertEqual(try width(#"\text{𝐀𝟎}"#), try width("𝐀𝟎"), accuracy: 1e-6, "\(backend)")
            XCTAssertEqual(try width(#"\text{ℝ}"#), try width(#"\mathbb{R}"#), accuracy: 1e-6, "\(backend)")
        }
    }

    func testTextSymbolsOnEveryBackend() throws {
        let engine = FormulaRenderer()
        let tex = #"\text{"*<>@| \AE\O\OE\P\S\ae\o\oe\ss\i\j\dag\ddag\degree° \pounds[]… \textbardbl\textbackslash –— 'a' ``b'' x·y \varvdots \checkmark\circledR\maltese\yen ðℎ Ð}"#
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            let metrics = try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics)
            XCTAssertGreaterThan(metrics.advance.value, 0, "\(backend)")
        }
        // Thorn has no KaTeX glyph (the fixed STIX Two fallback draws it there);
        // the OpenType text faces have one.
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            XCTAssertNotNil(try engine.render(.init(tex: #"\text{Þþ}"#, output: .pdf(backend))).metrics)
        }
        // KaTeX's HTML sets the degree sign at the glyph's own half-em advance.
        let degree = try XCTUnwrap(engine.render(.init(tex: #"\text{°}"#, output: .pdf(.kaTeXFonts))).metrics)
        XCTAssertEqual(degree.advance.value, 10, accuracy: 1e-3)
    }

    func testSmallSymbolsAndMacrosOnEveryBackend() throws {
        let engine = FormulaRenderer()
        let tex = #"\ulcorner x\urcorner\llcorner y\lrcorner a\not=b\notni c f'(x)+g''^2 a\dots b \Braket{a|b}\Set{x|y} \TeX\LaTeX\KaTeX \textregistered\text{a\small b}"#
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            let metrics = try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics)
            XCTAssertGreaterThan(metrics.advance.value, 0, "\(backend)")
        }
        // KaTeX's fonts have no \imageof (the STIX Two fallback draws it); STIX and Plex have one.
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            XCTAssertNotNil(try engine.render(.init(tex: #"\imageof\origof"#, output: .pdf(backend))).metrics)
        }
    }

    func testEquationNumbersOnEveryBackend() throws {
        let engine = FormulaRenderer()
        let tex = #"\begin{align}a&=b\\c&=\frac{d}{e}\notag\\f&=g\tag*{(*)}\end{align}"#
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            let numbered = try XCTUnwrap(engine.render(.init(tex: tex, mode: .display, output: .pdf(backend))).metrics)
            let starred = try XCTUnwrap(engine.render(.init(tex: tex.replacingOccurrences(of: "{align}", with: "{align*}")
                .replacingOccurrences(of: #"\tag*{(*)}"#, with: ""), mode: .display, output: .pdf(backend))).metrics)
            // The labels sit on both sides of the body, which stays centred.
            XCTAssertGreaterThan(numbered.advance.value, starred.advance.value + 2, "\(backend)")
            XCTAssertNotNil(try engine.render(.init(tex: #"E=mc^2\tag{1}"#, mode: .display, output: .pdf(backend))).metrics)
        }
    }

    func testGapClosingCommandsOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            for tex in [#"\href{https://a.b}{x}"#, #"\verb|a^b|"#, "a\u{00A0}b", #"\begin{matrix}a\\\vdots\\b\end{matrix}"#,
                        #"a\mapsfrom b"#, #"\reflectbox{ab}\mathreflectbox{\overrightarrow{x}}"#] {
                XCTAssertNoThrow(try engine.render(.init(tex: tex, output: .svg(backend))), "\(backend) \(tex)")
            }
            // A negative whole-formula advance is clamped to zero.
            let negative = try XCTUnwrap(engine.render(.init(tex: #"\negthickspace"#, output: .pdf(backend))).metrics)
            XCTAssertEqual(negative.advance.value, 0, "\(backend)")
            // Mirroring keeps the measures and draws through a mirror transform.
            let plain = try XCTUnwrap(engine.render(.init(tex: #"\mapsto"#, output: .pdf(backend))).metrics)
            let mirrored = try XCTUnwrap(engine.render(.init(tex: #"\mapsfrom"#, output: .pdf(backend))).metrics)
            XCTAssertEqual(mirrored.advance.value, plain.advance.value, accuracy: 1e-9, "\(backend)")
            let svg = String(decoding: try engine.render(.init(tex: #"\mapsfrom"#, output: .svg(backend))).data, as: UTF8.self)
            XCTAssertTrue(svg.contains("matrix(-1.0 0 0 1.0"), "\(backend)")
        }
    }

    func testControlSpaceScalesWithTheLocalSize() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func advance(_ tex: String) throws -> Double {
                try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics).advance.value
            }
            // A control space is a quarter of the local em, in a script as in text.
            let text = try advance(#"a\ b"#) - advance("ab")
            let script = try advance(#"x^{a\ b}"#) - advance("x^{ab}")
            XCTAssertEqual(try advance(#"x^{a\nobreakspace b}"#) - advance("x^{ab}"), script, accuracy: 1e-9, "\(backend)")
            if backend == .kaTeXFonts { XCTAssertEqual(script/text, 0.7, accuracy: 1e-9) }
            XCTAssertLessThan(script/text, 0.8, "\(backend)")
        }
    }

    func testKaTeXFontsFallBackToSTIXTwoForGlyphsTheyLack() throws {
        let engine = FormulaRenderer()
        func svg(_ tex: String, _ backend: MathFont = .kaTeXFonts) throws -> String {
            String(decoding: try engine.render(.init(tex: tex, output: .svg(backend))).data, as: UTF8.self)
        }
        // ⊶ ⊷, Þ þ and ☺ are in no KaTeX font: they come from STIX Two Math,
        // pinned by its hash; every other glyph stays in the KaTeX fonts.
        for tex in [#"a\origof b"#, #"a\imageof b"#, #"\text{Þaþ}"#, #"x+\char"263a"#] {
            let drawn = try svg(tex)
            XCTAssertTrue(drawn.contains("data-font-id=\"stix-two-math/2.13b171/regular\""), tex)
            XCTAssertTrue(drawn.contains("data-font-sha256=\"3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c\""), tex)
            XCTAssertTrue(drawn.contains("data-font-id=\"katex-0.19.0/"), tex)
        }
        XCTAssertFalse(try svg("a+b").contains("stix-two-math"))
        let thorn = try XCTUnwrap(engine.render(.init(tex: #"\text{Þ}"#, output: .pdf(.kaTeXFonts))).metrics)
        XCTAssertEqual(thorn.advance.value / 20, 0.572, accuracy: 1e-6)
    }

    func testTextAccentsOnTheKaTeXFonts() throws {
        let engine = FormulaRenderer()
        func metrics(_ tex: String) throws -> FormulaMetrics {
            try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(.kaTeXFonts))).metrics)
        }
        // The accent sits on the base without widening it; the circle of
        // \textcircled is wider than a letter and sets the width.
        for accent in [#"\^"#, #"\~"#, #"\c"#] {
            XCTAssertEqual(try metrics(#"\text{"# + accent + "{a}}").advance.value, try metrics(#"\text{a}"#).advance.value,
                           accuracy: 1e-9, accent)
        }
        XCTAssertGreaterThan(try metrics(#"\text{\^a}"#).ascent.value, try metrics(#"\text{a}"#).ascent.value)
        XCTAssertGreaterThan(try metrics(#"\text{\c c}"#).descent.value, try metrics(#"\text{c}"#).descent.value)
        XCTAssertGreaterThan(try metrics(#"\text{\textcircled a}"#).advance.value, try metrics(#"\text{a}"#).advance.value)
        XCTAssertEqual(try metrics(#"\copyright"#).advance.value, try metrics("©").advance.value, accuracy: 1e-9)
    }

    func testWideAccentsTakeTheLargestVariantOverLongBodies() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.stixTwo, .ibmPlex] {
            func metrics(_ tex: String) throws -> FormulaMetrics {
                try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics)
            }
            // A body wider than every variant keeps its width; the accent is
            // the largest variant, so a still longer body adds no height.
            for accent in [#"\widehat"#, #"\widetilde"#, #"\widecheck"#, #"\utilde"#] {
                let long = try metrics(accent + "{a+b+c+d+e+f+g+h}"), longer = try metrics(accent + "{a+b+c+d+e+f+g+h+i+j+k+l}")
                let body = try metrics("a+b+c+d+e+f+g+h")
                XCTAssertEqual(long.advance.value, body.advance.value, accuracy: 1e-6, "\(backend) \(accent)")
                XCTAssertEqual(long.ascent.value + long.descent.value, longer.ascent.value + longer.descent.value,
                               accuracy: 1e-6, "\(backend) \(accent)")
            }
        }
    }

    func testDoubleAcuteInMathOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            func metrics(_ tex: String) throws -> FormulaMetrics {
                try XCTUnwrap(engine.render(.init(tex: tex, output: .pdf(backend))).metrics)
            }
            // \H sits over its base like \acute, without widening it.
            let accented = try metrics(#"\H{a}"#), plain = try metrics("a")
            XCTAssertEqual(accented.advance.value, plain.advance.value, accuracy: 1e-6, "\(backend)")
            XCTAssertGreaterThan(accented.ascent.value, plain.ascent.value, "\(backend)")
        }
    }

    func testCommutativeDiagramsOnEveryBackend() throws {
        let engine = FormulaRenderer()
        let tex = #"\begin{CD}X @<{f\circ g}<\mathrm{h}< Y @. Z\\ @VgVyV @| @AqApA\\ U @>>> V @= W\end{CD}"#
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            let metrics = try XCTUnwrap(engine.render(.init(tex: tex, mode: .display, output: .pdf(backend))).metrics)
            let x = try XCTUnwrap(engine.render(.init(tex: "X", mode: .display, output: .pdf(backend))).metrics)
            // Three rows on a 3ex baselineskip with \jot, three columns around 3em arrows.
            XCTAssertGreaterThan(metrics.ascent.value + metrics.descent.value, 4*(x.ascent.value + x.descent.value), "\(backend)")
            XCTAssertGreaterThan(metrics.advance.value, 7*x.advance.value, "\(backend)")
            XCTAssertNoThrow(try engine.render(.init(tex: tex, mode: .display, output: .svg(backend))), "\(backend)")
            XCTAssertThrowsError(try engine.render(.init(tex: tex, output: .svg(backend))), "\(backend)")
        }
    }

    func testMathMLAndFailures() throws {
        let engine = FormulaRenderer()
        let mathML = try engine.render(.init(tex: #"x^2"#, output: .presentationMathML()))
        XCTAssertTrue(String(decoding: mathML.data, as: UTF8.self).contains("<math"))
        XCTAssertThrowsError(try engine.render(.init(tex: #"\frac{a"#, output: .svg(.stixTwo)))) { error in
            XCTAssertEqual((error as? FormulaFailure)?.stage, .source)
        }
        XCTAssertThrowsError(try engine.render(.init(tex: "x", output: .pdf(.stixTwo), background: .black))) { error in
            XCTAssertEqual((error as? FormulaFailure)?.stage, .request)
        }
    }

    func testWritesAtomically() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("headless-\(UUID()).svg")
        defer { try? FileManager.default.removeItem(at: url) }
        let result = try FormulaRenderer().write(.init(tex: #"\sum_{k=1}^n k"#, mode: .display, output: .svg(.kaTeXFonts)), to: url)
        XCTAssertEqual(try Data(contentsOf: url), result.data)
    }

    func testFailureReadsAsItsMessage() {
        XCTAssertThrowsError(try FormulaRenderer().render(.init(tex: #"\frac{a"#, output: .svg(.stixTwo)))) { error in
            guard let failure = error as? FormulaFailure else { return XCTFail("unexpected error \(error)") }
            XCTAssertEqual(failure.errorDescription, failure.message)
            XCTAssertEqual(failure.localizedDescription, failure.message)
            XCTAssertEqual(String(describing: failure), failure.message)
        }
    }
}

final class RendererRenderOptionsLinuxTests: XCTestCase {
    func testMacrosAndErrorFallbackOnEveryBackend() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            let options = RenderOptions(macros: [#"\RR"#: #"\mathbb{R}"#])
            let viaMacro = try engine.render(.init(tex: #"\RR^n"#, output: .svg(backend), options: options))
            let direct = try engine.render(.init(tex: #"\mathbb{R}^n"#, output: .svg(backend)))
            XCTAssertEqual(viaMacro.data, direct.data, "\(backend)")
            XCTAssertThrowsError(try engine.render(.init(tex: #"\frac{1"#, output: .svg(backend))))
            let fallback = try engine.render(.init(tex: #"\frac{1"#, output: .svg(backend),
                                                   options: .init(throwOnError: false, errorColor: "#c00")))
            XCTAssertFalse(fallback.diagnostics.isEmpty)
            XCTAssertTrue(String(decoding: fallback.data, as: UTF8.self).contains("rgb(80.0%,0%,0%)"), "\(backend)")
        }
        let mathML = try engine.render(.init(tex: "a<", output: .presentationMathML(), options: .init(throwOnError: false)))
        XCTAssertTrue(mathML.diagnostics.isEmpty)
        let failed = try engine.render(.init(tex: #"\sqrt{"#, output: .presentationMathML(), options: .init(throwOnError: false)))
        XCTAssertTrue(String(decoding: failed.data, as: UTF8.self).contains(##"<mtext mathcolor="#cc0000">\sqrt{</mtext>"##))
    }

    func testTrustedLinksDrawTheirBody() throws {
        let engine = FormulaRenderer()
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            let link = try engine.render(.init(tex: #"x+\href{https://katex.org}{y^2}"#, output: .svg(backend), options: .init(trust: .all)))
            let plain = try engine.render(.init(tex: "x+y^2", output: .svg(backend)))
            XCTAssertEqual(link.data, plain.data, "\(backend)")
        }
        let mathML = try engine.render(.init(tex: #"\url{https://a.b}"#, output: .presentationMathML(), options: .init(trust: .links)))
        XCTAssertTrue(String(decoding: mathML.data, as: UTF8.self).contains(#"href="https://a.b""#))
    }

    func testLayoutOptionsOnEveryBackend() throws {
        let engine = FormulaRenderer()
        func svg(_ tex: String, _ backend: MathFont, _ options: RenderOptions = .init(), mode: MathMode = .inline) throws -> String {
            String(decoding: try engine.render(.init(tex: tex, mode: mode, output: .svg(backend), options: options)).data, as: UTF8.self)
        }
        func width(_ svg: String) throws -> Double {
            let start = try XCTUnwrap(svg.range(of: #"width=""#)).upperBound
            return try XCTUnwrap(Double(svg[start...].prefix { $0 != "\"" }))
        }
        for backend in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            // maxSize caps every size from the source, here at 2em.
            let capped = RenderOptions(maxSize: 2)
            XCTAssertEqual(try svg(#"a\rule{10em}{1em}b\kern9em c"#, backend, capped), try svg(#"a\rule{2em}{1em}b\kern2em c"#, backend), "\(backend)")
            XCTAssertNotEqual(try svg(#"a\rule{10em}{1em}b"#, backend), try svg(#"a\rule{2em}{1em}b"#, backend))
            // minRuleThickness thickens bars, lines, radicals, rules and frames.
            for tex in [#"\frac{a}{b}"#, #"\sqrt{x}"#, #"\overline{y}"#, #"\fbox{z}"#, #"\begin{array}{|c|}\hline 1\end{array}"#] {
                XCTAssertNotEqual(try svg(tex, backend, .init(minRuleThickness: 0.2)), try svg(tex, backend), "\(backend) \(tex)")
                XCTAssertEqual(try svg(tex, backend, .init(minRuleThickness: 0.001)), try svg(tex, backend), "\(backend) \(tex)")
            }
            // leqno moves the tags left; fleqn drops the centring margin.
            let tagged = #"E=mc^2\tag{1}"#
            let plain = try svg(tagged, backend, mode: .display)
            let left = try svg(tagged, backend, .init(leqno: true), mode: .display)
            let flush = try svg(tagged, backend, .init(fleqn: true), mode: .display)
            XCTAssertNotEqual(left, plain); XCTAssertEqual(try width(left), try width(plain))
            XCTAssertLessThan(try width(flush), try width(plain))
        }
    }

    func testExpansionOptionsOnTheNativeEngine() throws {
        let engine = FormulaRenderer()
        let chain = #"\def\a{x}\def\b{\a\a}\def\c{\b\b}\c"#
        XCTAssertThrowsError(try engine.render(.init(tex: chain, output: .svg(.stixTwo), options: .init(maxExpand: 2))))
        let drawn = try engine.render(.init(tex: #"\def\k{k}\k"#, output: .svg(.kaTeXFonts), options: .init(globalGroup: true)))
        XCTAssertEqual(drawn.macros, [#"\k"#: "k"])
        let mathML = try engine.render(.init(tex: #"\gdef\k{k}"#, output: .presentationMathML()))
        XCTAssertEqual(mathML.macros, [#"\k"#: "k"])
    }

    func testArrayStretchScalesTableRowsAsKaTeXDoes() throws {
        let engine = FormulaRenderer()
        func extent(_ tex: String, _ options: RenderOptions = .init(),
                    _ output: OutputFormat = .svg(.kaTeXFonts)) throws -> Double {
            let rendered = try engine.render(.init(tex: tex, output: output, pointSize: 100, options: options))
            let metrics = try XCTUnwrap(rendered.metrics)
            return (metrics.ascent.value + metrics.descent.value) / 100
        }
        let array = #"\begin{array}{cc}a&b\\c&d\end{array}"#
        // Two rows of 1.2em struts: KaTeX's 2.4em, then 3.6em at 1.5.
        for output in [OutputFormat.svg(.kaTeXFonts), .svg(.stixTwo)] {
            let plain = try extent(array, .init(), output)
            XCTAssertEqual(try extent(#"\def\arraystretch{1.5}"# + array, .init(), output), plain * 1.5, accuracy: 0.001)
            XCTAssertEqual(try extent(array, .init(macros: [#"\arraystretch"#: "1.5"]), output), plain * 1.5, accuracy: 0.001)
        }
        XCTAssertEqual(try extent(array), 2.4, accuracy: 0.001)
        // A definition in the formula wins over the option; parseFloat reads a prefix.
        XCTAssertEqual(try extent(#"\def\arraystretch{2}"# + array, .init(macros: [#"\arraystretch"#: "1.5"])), 4.8, accuracy: 0.001)
        XCTAssertEqual(try extent(#"\def\arraystretch{2em}"# + array), 4.8, accuracy: 0.001)
        // A group ends the definition; cases keeps its own stretch.
        XCTAssertEqual(try extent(#"{\def\arraystretch{2}}"# + array), 2.4, accuracy: 0.001)
        let cases = #"\begin{cases}a\\c\end{cases}"#
        XCTAssertEqual(try extent(#"\def\arraystretch{2}"# + cases), try extent(cases), accuracy: 0.001)
        for value in ["0", "x", "-1"] {
            XCTAssertThrowsError(try extent(#"\def\arraystretch{"# + value + "}" + array)) { error in
                XCTAssertEqual((error as? FormulaFailure)?.diagnostics.first?.message, "Invalid \\arraystretch: " + value)
            }
        }
    }
}

extension FormulaRendererLinuxTests {
    /// Text longer than one shaped run (1,024 characters) draws in every font,
    /// and so does a formula drawn as its long source (1,261 characters) after
    /// exceeding the depth budget.
    func testLongTextAndTheErrorFallbackDrawInEveryFont() throws {
        let engine = FormulaRenderer()
        let long = #"\text{"# + String(repeating: "a", count: 1_100) + "}"
        let deep = String(repeating: #"\sqrt{"#, count: 180) + "x" + String(repeating: "}", count: 180)
        for font in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
            XCTAssertNoThrow(try engine.render(.init(tex: long, output: .svg(font))), "\(font)")
            let fallback = try engine.render(.init(tex: deep, output: .svg(font), options: .init(throwOnError: false)))
            XCTAssertEqual(fallback.diagnostics.first?.code, .resourceExhausted, "\(font)")
        }
    }
}

extension FormulaRendererLinuxTests {
    /// A render that stops at a limit says so in words, not as an internal value.
    func testFailuresAtALimitHaveReadableMessages() throws {
        let engine = FormulaRenderer()
        for output in [OutputFormat.svg(.stixTwo), .png(.ibmPlex, pixelsPerPoint: 2), .pdf(.kaTeXFonts)] {
            do {
                _ = try engine.render(.init(tex: #"\frac{a+b}{c}"#, output: output, budgets: .init(drawOperations: 2)))
                XCTFail("\(output) rendered beyond its budget")
            } catch let failure as FormulaFailure {
                XCTAssertFalse(failure.message.contains("Failure("), failure.message)
                XCTAssertFalse(failure.message.contains("limitExceeded("), failure.message)
            }
        }
        XCTAssertThrowsError(try engine.render(.init(tex: "x", output: .png(.ibmPlex, pixelsPerPoint: 2), maxPixels: 10))) {
            XCTAssertEqual(($0 as? FormulaFailure)?.message, "Limit exceeded: PNG dimensions or pixel limit")
        }
    }
}

extension FormulaRendererLinuxTests {
    /// A character without metrics in the KaTeX fonts is named as KaTeX names it.
    func testMissingCharacterMetricsAreNamedAsInKaTeX() throws {
        XCTAssertThrowsError(try FormulaRenderer().render(.init(tex: #"\left( x\textit| x\right)"#,
                                                                 output: .png(.kaTeXFonts, pixelsPerPoint: 1)))) {
            XCTAssertEqual(($0 as? FormulaFailure)?.diagnostics.first?.message,
                           "No character metrics for '|' (U+007C) in style 'Main-Italic'")
        }
    }
}
