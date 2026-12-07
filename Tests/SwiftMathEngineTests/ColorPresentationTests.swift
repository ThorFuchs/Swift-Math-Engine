import XCTest
import SwiftMathEngine
#if canImport(FoundationXML)
import FoundationXML
#endif

private final class GlyphPaintObserver: NSObject, XMLParserDelegate {
    private var stack: [String?] = []
    private(set) var colors: [String?] = []
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        let color = attributes["fill"] ?? stack.last ?? nil
        stack.append(color)
        if attributes["data-glyph"] != nil { colors.append(color) }
    }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) { _ = stack.popLast() }
}

private final class RulePaintObserver: NSObject, XMLParserDelegate {
    private var stack: [String?] = []
    private(set) var colors: [String?] = []
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        let color = attributes["fill"] ?? stack.last ?? nil
        stack.append(color)
        if name == "rect" { colors.append(color) }
    }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) { _ = stack.popLast() }
}

final class ColorPresentationTests: XCTestCase {
    func testMathForegroundScopesPreserveSpacingAndPaintBothProfiles() throws {
        let engine = MathEngine()
        let plain = try engine.compile("a+b")
        let variants = [#"\textcolor{red}{a+}b"#, #"a\textcolor{#f00}{+}b"#, #"\color{ff0000}a+b"#]
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            options.foreground = MathColor(red: 0, green: 0, blue: 1)
            let normal = try engine.withLayout(plain, options: options, outputs: [.svg]) { $0[0] }
            for source in variants {
                let compiled = try engine.compile(source)
                let markup = try engine.presentationMathML(compiled).markup
                XCTAssertTrue(markup.contains("mathcolor=\"#ff0000\""), source)
                let outputs = try engine.withLayout(compiled, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs[0].width, normal.width, accuracy: 0.00001, source)
                XCTAssertEqual(outputs[0].height, normal.height, accuracy: 0.00001, source)
                let svg = String(decoding: outputs[0].data, as: UTF8.self)
                XCTAssertTrue(svg.contains("fill=\"rgb(100.0%,0%,0%)\""), source)
                XCTAssertTrue(svg.contains("fill=\"rgb(0%,0%,100.0%)\""), source)
            }
        }
    }

    func testNestedColorsMacrosInvalidInputsAndRecovery() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\R#1{\textcolor{red}{#1}}"#, documentID: "caller.color")])
        let source = #"\R{x+\textcolor{#00ff0080}{y}}+z"#
        let expression = try engine.compile(source, options: options)
        let markup = try engine.presentationMathML(expression).markup
        XCTAssertTrue(markup.contains("mathcolor=\"#ff0000\""))
        XCTAssertTrue(markup.contains("mathcolor=\"#00ff0080\""))
        XCTAssertTrue(markup.contains("caller.color"))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let svg = try engine.svg(expression, options: layout)
            XCTAssertTrue(svg.contains("fill-opacity=\"0.5019607843137255\""))
        }
        for source in [#"\textcolor{#12}{x}"#, #"\textcolor{red}"#, #"\textcolor{bad!}{x}"#, "\\textcolor{K}{x}"] {
            XCTAssertThrowsError(try engine.compile(source), source)
        }
        XCTAssertThrowsError(try engine.compile(#"\textcolor{notacolor}{x}"#)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "unsupportedFeature" } == true)
        }
        let core = try engine.mathMLCore(expression).markup
        XCTAssertTrue(core.contains("mathcolor=\"#ff0000\""))
        XCTAssertTrue(core.contains("mathcolor=\"#00ff0080\""))
        XCTAssertNoThrow(try engine.compile("x+1"))
    }
    func testCurrentColorScopesRightDelimitersAndRestoresGroups() throws {
        let engine = MathEngine()
        let cases: [(String, [String?])] = [
            (#"\left(x\color{red}y\right)+z"#, ["#ff0000"]),
            (#"\left(x\color{red}y\right)+\left(a\right)"#, ["#ff0000", "#ff0000"]),
            (#"\left(x{\color{red}y}\right)"#, [nil]),
            (#"{\color{red}\left(x\color{blue}y\right)}+\left(a\right)"#, ["#0000ff", nil]),
            (#"\color{red}\left(x{\color{blue}y}\right)"#, ["#ff0000"]),
            (#"\textcolor{red}{\left(x\right)}"#, ["#ff0000"]),
        ]
        let regex = try NSRegularExpression(pattern: #"<mo\b[^>]*>\)</mo>"#)
        for (source, expected) in cases {
            let compiled = try engine.compile(source)
            let markup = try engine.presentationMathML(compiled).markup
            let ns = markup as NSString
            let matches = regex.matches(in: markup, range: NSRange(location: 0, length: ns.length))
            XCTAssertEqual(matches.count, expected.count, source)
            for (match, color) in zip(matches, expected) {
                let element = ns.substring(with: match.range)
                if let color { XCTAssertTrue(element.contains("mathcolor=\"" + color + "\""), source) }
                else { XCTAssertFalse(element.contains("mathcolor="), source) }
            }
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let svg = try engine.svg(compiled, options: options)
                XCTAssertTrue(svg.contains("<svg"), source)
                if source == #"\left(x\color{red}y\right)+z"# {
                    let observer = GlyphPaintObserver(), parser = XMLParser(data: Data(svg.utf8))
                    parser.delegate = observer
                    XCTAssertTrue(parser.parse(), source)
                    XCTAssertEqual(observer.colors.count, 6, source)
                    if observer.colors.count == 6 {
                        XCTAssertEqual(observer.colors[2], "rgb(100.0%,0%,0%)", source)
                        XCTAssertEqual(observer.colors[3], "rgb(100.0%,0%,0%)", source)
                        XCTAssertEqual(observer.colors[4], "rgb(0%,0%,0%)", source)
                    }
                }
            }
        }
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\RightRed{\color{red}}"#, documentID: "caller.right")])
        let source = #"\left(x\RightRed y\right)"#
        let markup = try engine.presentationMathML(engine.compile(source, options: options)).markup
        XCTAssertTrue(markup.contains("caller.right")); XCTAssertTrue(markup.contains("mathcolor=\"#ff0000\""))
    }

    func testCurrentColorNamespaceRefusalsBudgetsAndRecovery() throws {
        let engine = MathEngine()
        let restored = #"\color{red}\left(x{\def\current@color{blue}y}\right)"#
        XCTAssertNoThrow(try engine.presentationMathML(engine.compile(restored)))
        for source in [#"\color{red}\left(x\def\current@color{blue}y\right)"#,
                       #"{\color{red}\gdef\current@color{blue}}\left(x\right)"#] {
            XCTAssertThrowsError(try engine.compile(source), source)
        }
        var recursive = MathCompileOptions()
        recursive.macroSet = MathMacroSet([.init(source: #"\def\Color{\color{red}\Color}"#, documentID: "recursive.color")])
        recursive.limits.expansionSteps = 2
        XCTAssertThrowsError(try engine.compile(#"\left(x\Color\right)"#, options: recursive)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "resourceExhausted" } == true)
        }
        XCTAssertThrowsError(try engine.compile(#"\textcolor{currentColor}{x}"#)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "unsupportedFeature" } == true)
        }
        XCTAssertNoThrow(try engine.compile(#"\left(x\color{red}y\right)"#))
    }

    func testCoreForegroundKeepsSpacingAndTypedBoxRefusals() throws {
        let engine = MathEngine()
        for source in [#"a\textcolor{red}{+}b"#, #"\textcolor{blue}{\frac{x}{\sqrt{y}}}"#, #"\color{#abc} x+1"#] {
            let core = try engine.mathMLCore(engine.compile(source)).markup
            XCTAssertTrue(core.contains("mathcolor="), source)
            XCTAssertFalse(core.contains("mathbackground="), source)
        }
        XCTAssertThrowsError(try engine.mathMLCore(engine.compile(#"\colorbox{yellow}{A}"#))) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
    }

    func testTextModeColorAndNestedMath() throws {
        let engine = MathEngine()
        let sources = [#"\text{a \textcolor{red}{bold} z}"#,
                       #"\text{a \color{blue}b \textcolor{red}{c} d}"#,
                       #"\text{\textcolor{red}{text $x^2$} end}"#,
                       #"\text{$\color{red}x\over y$}"#]
        for source in sources {
            let compiled = try engine.compile(source)
            let markup = try engine.presentationMathML(compiled).markup
            XCTAssertTrue(markup.contains("mathcolor=\"#ff0000\"") || markup.contains("mathcolor=\"#0000ff\""), source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let svg = try engine.svg(compiled, options: options)
                XCTAssertTrue(svg.contains("fill=\"rgb(100.0%,0%,0%)\"") || svg.contains("fill=\"rgb(0%,0%,100.0%)\""), source)
            }
        }
    }

    func testColoredMathematicalStructures() throws {
        let engine = MathEngine()
        for source in [#"\textcolor{red}{\frac{x}{\sqrt{y}}}"#, #"\textcolor{blue}{\sum_{i=1}^{n}x_i}"#,
                       #"\xrightarrow{\textcolor{red}{a}}"#] {
            let compiled = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(compiled).markup.contains("mathcolor="), source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let outputs = try engine.withLayout(compiled, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                XCTAssertTrue(String(decoding: outputs[0].data, as: UTF8.self).contains("fill=\"rgb("))
            }
        }
    }

    func testColorSyntaxAndCallerShadowing() throws {
        let engine = MathEngine()
        for (spec, expected) in [("#abc", "#aabbcc"), ("#AbC8", "#aabbcc88"), ("AABBCC", "#aabbcc"), ("LightSkyBlue", "#87cefa"), ("transparent", "#00000000")] {
            let compiled = try engine.compile("\\textcolor{" + spec + "}{x}")
            XCTAssertTrue(try engine.presentationMathML(compiled).markup.contains("mathcolor=\"" + expected + "\""), spec)
        }
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\textcolor#1#2{#2}"#, documentID: "caller.shadow")])
        let shadowed = try engine.compile(#"\textcolor{red}{x}"#, options: options)
        XCTAssertFalse(try engine.presentationMathML(shadowed).markup.contains("mathcolor="))

    }

    func testForegroundBoxUsesSharedTextAndPhysicalLayout() throws {
        let engine = MathEngine()
        var compile = MathCompileOptions()
        compile.macroSet = MathMacroSet([.init(source: #"\def\B#1{\fbox{#1}}"#, documentID: "caller.fbox")])
        let examples = [#"\fbox{A $x^2$}"#, #"\text{a \fbox{b $x$} z}"#,
                        #"\textcolor{red}{\B{A $\frac{x}{2}$}}"#, #"\fbox{}"#]
        for source in examples {
            let expression = try engine.compile(source, options: compile)
            let markup = try engine.presentationMathML(expression).markup
            XCTAssertTrue(markup.contains("<menclose") && markup.contains("notation=\"box\""), source)
            if source.contains(#"\B"#) { XCTAssertTrue(markup.contains("caller.fbox")) }
            XCTAssertThrowsError(try engine.mathMLCore(expression)) { error in
                XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
            }
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                options.foreground = MathColor(red: 0, green: 0, blue: 1)
                let output = try engine.withLayout(expression, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(output.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let svg = String(decoding: output[0].data, as: UTF8.self)
                XCTAssertTrue(svg.contains("<rect"), source)
                let observer = RulePaintObserver(), parser = XMLParser(data: Data(svg.utf8))
                parser.delegate = observer
                XCTAssertTrue(parser.parse(), source)
                XCTAssertGreaterThanOrEqual(observer.colors.count, 4, source)
                let expected = source.contains(#"\B"#) ? "rgb(100.0%,0%,0%)" : "rgb(0%,0%,100.0%)"
                XCTAssertTrue(observer.colors.allSatisfy { $0 == expected }, source)
            }
        }
        let shadowed = try engine.compile(#"\def\fbox#1{#1}\fbox{x}"#)
        XCTAssertFalse(try engine.presentationMathML(shadowed).markup.contains("<menclose"))
        XCTAssertThrowsError(try engine.compile(#"\fbox{"#))
        XCTAssertNoThrow(try engine.compile(#"\fbox{ok}"#))
    }

    func testColorBoxMathMLAndPhysicalOutput() throws {
        let engine = MathEngine()
        for (source, background, border) in [(#"\colorbox{yellow}{A $x$}"#, "#ffff00", nil as String?),
                                               (#"\fcolorbox{red}{#00ff00}{test}"#, "#00ff00", "#ff0000" as String?),
                                               (#"\colorbox{yellow}a+x"#, "#ffff00", nil as String?)] {
            let compiled = try engine.compile(source)
            let markup = try engine.presentationMathML(compiled).markup
            XCTAssertTrue(markup.contains("mathbackground=\"" + background + "\""), source)
            if let border { XCTAssertTrue(markup.contains("solid " + border), source) }
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let outputs = try engine.withLayout(compiled, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                let svg = String(decoding: outputs[0].data, as: UTF8.self)
                XCTAssertTrue(svg.contains("<rect"), source)
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                XCTAssertLessThan(try XCTUnwrap(svg.range(of: "<rect")?.lowerBound), try XCTUnwrap(svg.range(of: "data-glyph=")?.lowerBound), source)
            }
        }
    }

    func testColorBoxFailuresAndRecovery() throws {
        let engine = MathEngine()
        for source in [#"\colorbox{#12}{x}"#, #"\fcolorbox{red}{bad!}{x}"#,
                       #"\fcolorbox{bad!}{yellow}{x}"#, #"\colorbox{yellow}"#] {
            XCTAssertThrowsError(try engine.compile(source), source)
        }
        XCTAssertNoThrow(try engine.compile(#"\colorbox{yellow}{}+x"#))
        let compiled = try engine.compile(#"\colorbox{yellow}a+x"#)
        let markup = try engine.presentationMathML(compiled).markup
        XCTAssertTrue(markup.contains("mathbackground=\"#ffff00\""))
        XCTAssertTrue(markup.contains(">+</mo>"))
    }

    func testNestedColorBoxesAndReferencePadding() throws {
        let engine = MathEngine()
        let plain = try engine.compile(#"\text{abc}"#)
        let boxed = try engine.compile(#"\colorbox{yellow}{abc}"#)
        let framed = try engine.compile(#"\fcolorbox{red}{yellow}{abc}"#)
        let nested = try engine.compile(#"\textcolor{blue}{\colorbox{yellow}{A \fcolorbox{red}{#00ff0080}{B} C}}"#)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile; options.pointSize = 20
            let a = try engine.withLayout(plain, options: options, outputs: [.svg]) { $0[0] }
            let b = try engine.withLayout(boxed, options: options, outputs: [.svg]) { $0[0] }
            let c = try engine.withLayout(framed, options: options, outputs: [.svg]) { $0[0] }
            XCTAssertEqual(b.width - a.width, 12, accuracy: 0.001)
            XCTAssertEqual(c.width, b.width, accuracy: 0.001)
            XCTAssertEqual(c.height - b.height, 1.6, accuracy: 0.001)
            let svg = try engine.svg(nested, options: options)
            XCTAssertTrue(svg.contains("fill=\"rgb(100.0%,100.0%,0%)\""))
            XCTAssertTrue(svg.contains("fill-opacity=\"0.5019607843137255\""))
            XCTAssertTrue(svg.contains("fill=\"rgb(0%,0%,100.0%)\""))
        }
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\Box#1{\fcolorbox{red}{yellow}{#1}}"#, documentID: "caller.box")])
        let source = #"\Box{hello}"#
        let result = try engine.presentationMathML(engine.compile(source, options: options)).markup
        XCTAssertTrue(result.contains("caller.box")); XCTAssertTrue(result.contains(source))
        XCTAssertThrowsError(try engine.mathMLCore(engine.compile(source, options: options)))
    }

}
