import XCTest
import SwiftMathEngine

final class TextUnicodeCompositionTests: XCTestCase {
    func testNamedTextSymbolsRenderInBothProfiles() throws {
        let engine = MathEngine()
        for command in ["ae", "oe", "o", "AE", "OE", "O", "ss", "i", "j", "textendash", "textemdash", "textquoteleft", "textquoteright", "textquotedblleft", "textquotedblright"] {
            let source = "\\text{" + "\\" + command + " }"
            let value = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(value).markup.contains(source), command)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                XCTAssertFalse(try engine.svg(value, options: options).isEmpty, "\(command) / \(profile)")
            }
        }
    }
    func testTextAccentCommandsAndRecovery() throws {
        let engine = MathEngine()
        for source in ["\\text{\\'{e}}", "\\text{\\`{a}}", "\\text{\\c{c}}", "\\text{\\r{A}}", "\\text{\\\"{u}}", #"\text{\^{e}}"#, #"\text{\~{n}}"#, #"\text{\={a}}"#, #"\text{\u{a}}"#, #"\text{\.{z}}"#, #"\text{\H{o}}"#, #"\text{\v{c}}"#] {
            let compiled = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(compiled).markup.contains(source.replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "'", with: "&apos;")))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let outputs = try engine.withLayout(compiled, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            }
        }
        XCTAssertNoThrow(try engine.compile("\\text{\\'{}}"))
        XCTAssertThrowsError(try engine.compile("\\text{\\'}"))
        XCTAssertThrowsError(try engine.compile("\\text{\\'{a}"))
        XCTAssertNoThrow(try engine.compile("\\text{ok}"))
    }
    func testCallerMacroCanGenerateAnAccentInNestedMath() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\A{\'{e}}"#, documentID: "caller.accent")])
        let source = #"\frac{\text{\A}}{\sqrt{x}}"#
        let expression = try engine.compile(source, options: options)
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains(source))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            XCTAssertFalse(try engine.svg(expression, options: layout).isEmpty)
        }
    }
    func testAccentUsesPinnedFontAndGlyphIdentities() throws {
        let engine = MathEngine()
        let expression = try engine.compile(#"\text{\'{e}}"#)
        var options = MathLayoutOptions(); options.profile = .kaTeXCompatible
        let katex = try engine.svg(expression, options: options)
        XCTAssertTrue(katex.contains("data-font-id=\"katex-0.19.0/Main-Regular\""))
        XCTAssertTrue(katex.contains("data-glyph=\"71\""))
        XCTAssertTrue(katex.contains("data-glyph=\"120\""))
        options.profile = .openTypeMath
        let openType = try engine.svg(expression, options: options)
        XCTAssertTrue(openType.contains("data-font-id=\"stix-two-text/2.13b171/regular\""))
        XCTAssertTrue(openType.contains("data-glyph=\"330\""))
    }
    func testUnmappedAccentAndCircleRenderInBothProfiles() throws {
        let engine = MathEngine()
        for source in [#"\text{\'{q}}"#, #"\text{\v{b}}"#, #"\text{\textcircled{A}}"#, #"\text{\textcircled{1}}"#, #"\text{\textcircled{\ae}}"#, #"\text{\'{\i}}"#, "\\text{q\u{301}}"] {
            let expression = try engine.compile(source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let outputs = try engine.withLayout(expression, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"], source)
            }
        }
    }
    func testGroupedAndNestedTextAccentsRenderBothProfiles() throws {
        let engine = MathEngine()
        for source in [#"\text{\textcircled{ab}}"#, #"\text{\'{ab}}"#,
                       #"\text{\'{\v{a}}}"#, #"\text{\'{\textbf{ab}}}"#,
                       #"\text{\'{a{b}}}"#, #"\text{\textcircled{a $x^2$}}"#, #"\text{\'{}}"#,
                       #"\text{\'\textbf{ab}x}"#, #"\text{\textcircled\textit{ab}}"#] {
            let expression = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<mover"), source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let outputs = try engine.withLayout(expression, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"], source)
            }
        }
    }
    func testGroupedAccentMacroBeginningWithNestedModeOrColor() throws {
        let engine = MathEngine()
        let examples = [#"\def\M{$x^2$}\text{\textcircled{\M}}"#,
                        #"\def\M{\(\frac{x}{2}\)}\text{\'{\M}}"#,
                        #"\def\M{\textcolor{red}{ab}}\text{\'{\M}}"#,
                        #"\def\M{\sout{ab}}\text{\textcircled{\M}}"#]
        for source in examples {
            let expression = try engine.compile(source)
            XCTAssertEqual(expression.source, source)
            let markup = try engine.presentationMathML(expression).markup
            XCTAssertTrue(markup.contains("<mover"), source)
            if source.contains("textcolor") { XCTAssertTrue(markup.contains("mathcolor=\"#ff0000\"")) }
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let outputs = try engine.withLayout(expression, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            }
        }
        var caller = MathCompileOptions()
        caller.macroSet = MathMacroSet([.init(source: #"\def\M{$x^2$}"#, documentID: "caller.accent.math")])
        let external = try engine.compile(#"\text{\textcircled{\M}}"#, options: caller)
        XCTAssertTrue(try engine.presentationMathML(external).markup.contains("caller.accent.math"))
        XCTAssertThrowsError(try engine.compile(#"\def\M{$x}\text{\'{\M}}"#))
        XCTAssertNoThrow(try engine.compile(#"\text{\'{a}}"#))
    }

    func testCircledCallerMacroWithNestedFontScopes() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source:#"\def\A{\textbf{\textit{ab}}}"#, documentID:"accent.font.definition")])
        let source = #"\text{\textcircled{\A} z}"#
        let expression = try engine.compile(source, options:options)
        XCTAssertEqual(expression.source, source)
        let markup = try engine.presentationMathML(expression).markup
        XCTAssertTrue(markup.contains("<mover")); XCTAssertTrue(markup.contains("accent.font.definition"))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let outputs = try engine.withLayout(expression, options:layout, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
            XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
        }
        for nested in [#"\text{\textcircled{{\textbf{ab}}}}"#, #"\text{\textcircled{\textcircled{ab}}}"#] {
            let compiled = try engine.compile(nested)
            XCTAssertTrue(try engine.presentationMathML(compiled).markup.contains("<mover"))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var layout = MathLayoutOptions(); layout.profile = profile
                XCTAssertFalse(try engine.svg(compiled, options:layout).isEmpty)
            }
        }
        let missingFace = try engine.compile(#"\text{\textcircled{\texttt{\textbf{ab}}}}"#)
        var unsupportedLayout = MathLayoutOptions(); unsupportedLayout.profile = .openTypeMath
        XCTAssertThrowsError(try engine.svg(missingFace, options:unsupportedLayout)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
        // The reference does not admit a text accent itself as an unbraced primitive argument.
        XCTAssertThrowsError(try engine.compile(#"\text{\'\v{a}}"#))
        XCTAssertNoThrow(try engine.compile(#"\text{\'{\v{a}}}"#))
    }

    func testGroupedAccentHonorsDepthBudgetAndRecovers() throws {
        let engine = MathEngine()
        let source = #"\text{\'{a{b{c{d}}}}}"#
        var options = MathCompileOptions(); options.limits.depth = 4
        XCTAssertThrowsError(try engine.compile(source, options: options)) { error in
            guard let failure = error as? MathCompilationError else { return XCTFail("Expected typed compilation error") }
            XCTAssertTrue(failure.diagnostics.contains { $0.code.rawValue == "resourceExhausted" })
        }
        XCTAssertNoThrow(try engine.compile(source))
    }
    func testCircledTextReservesSpaceForFollowingGlyph() throws {
        let engine = MathEngine()
        let circle = try engine.compile(#"\text{\textcircled{A}}"#)
        let followed = try engine.compile(#"\text{\textcircled{A}X}"#)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let a = try engine.withLayout(circle, options: options, outputs: [.svg]) { $0[0] }
            let b = try engine.withLayout(followed, options: options, outputs: [.svg]) { $0[0] }
            XCTAssertGreaterThan(b.width, a.width + 4, "Following glyph must not overlap the circle")
        }
    }
    func testPinnedAdditionalSymbolsUseBothProfiles() throws {
        let engine = MathEngine()
        for command in ["yen", "circledR", "checkmark", "maltese", "textbardbl", "varvdots", "degree", "textdegree"] {
            let expression = try engine.compile("\\text{\\" + command + " }")
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let svg = try engine.svg(expression, options: options)
                XCTAssertTrue(svg.contains("data-glyph=\""), command)
                if ["yen", "circledR", "checkmark", "maltese"].contains(command) && profile == .kaTeXCompatible {
                    XCTAssertTrue(svg.contains("katex-0.19.0/AMS-Regular"), command)
                }
                if ["checkmark", "maltese", "textbardbl", "varvdots"].contains(command) && profile == .openTypeMath {
                    XCTAssertTrue(svg.contains("stix-two-math/2.13b171/regular"), command)
                }
            }
        }
    }
    func testLiteralTextLigaturesAndFollowingBoundaries() throws {
        let engine = MathEngine()
        for source in [#"\text{a--b---c ``d'' `e' z}"#, #"\text{a-b}"#] {
            let expression = try engine.compile(source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                XCTAssertFalse(try engine.svg(expression, options: options).isEmpty)
            }
        }
        XCTAssertNoThrow(try engine.compile(#"\text{a-\textbf{x}}"#))
    }
    func testLiteralMiddleDotAndEthUseSelectedResources() throws {
        let engine = MathEngine()
        let dot = try engine.compile("\\text{·}")
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            XCTAssertFalse(try engine.svg(dot, options: options).isEmpty)
        }
        let eth = try engine.compile("\\text{ð}")
        var openType = MathLayoutOptions(); openType.profile = .openTypeMath
        XCTAssertFalse(try engine.svg(eth, options: openType).isEmpty)
        var katex = MathLayoutOptions(); katex.profile = .kaTeXCompatible
        XCTAssertThrowsError(try engine.svg(eth, options: katex))
    }
    func testUnavailableMappingsRefuseAndDoNotPoisonNextRequest() throws {
        let engine = MathEngine()
        let degree = try engine.compile("\\textsf{\\textcircled{A}}")
        var katex = MathLayoutOptions(); katex.profile = .kaTeXCompatible
        XCTAssertThrowsError(try engine.svg(degree, options: katex)) { error in
            guard let output = error as? MathOutputError else { return XCTFail("Expected typed output error") }
            XCTAssertEqual(output.kind, .unsupported)
            XCTAssertTrue(output.diagnostics.contains { $0.code.rawValue == "unsupportedFeature" })
        }
        XCTAssertThrowsError(try engine.compile("\\text{q\u{34f}}"))
        XCTAssertNoThrow(try engine.compile("\\text{ok}"))
    }
    func testCombiningTextPreservesSourceAndRenders() throws {
        let engine = MathEngine()
        for source in ["\\text{cafe\u{301}}", "\\text{A\u{30a} and c\u{327}}", "\\text{a\u{304} c\u{30c}}", "\\text{ā č}"] {
            let value = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(value).markup.contains(source))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let outputs = try engine.withLayout(value, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            }
        }
    }
}
