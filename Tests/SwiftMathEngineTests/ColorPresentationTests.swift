import XCTest
import SwiftMathEngine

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
        XCTAssertThrowsError(try engine.compile(#"\left(x\color{red}y\right)"#)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "unsupportedFeature" } == true)
        }
        XCTAssertThrowsError(try engine.compile(#"\textcolor{notacolor}{x}"#)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "unsupportedFeature" } == true)
        }
        XCTAssertThrowsError(try engine.mathMLCore(expression)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
        XCTAssertNoThrow(try engine.compile("x+1"))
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
        for source in [#"\colorbox{yellow}{hello}"#, #"\fcolorbox{red}{yellow}{hello}"#] {
            XCTAssertThrowsError(try engine.compile(source)) { error in
                XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "unsupportedFeature" } == true, source)
            }
        }
    }

}
