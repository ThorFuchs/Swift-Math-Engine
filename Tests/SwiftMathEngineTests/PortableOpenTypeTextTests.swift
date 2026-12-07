import XCTest
import SwiftMathEngine

final class PortableOpenTypeTextTests: XCTestCase {
    func testOpenTypeTextComposesWithMathAndStyle() throws {
        let engine = MathEngine()
        let sources = [#"\text{München $x^2$}"#, #"\textbf{bold}+\textit{italic}+\textbf{\textit{both}}"#,
                       #"\def\T#1{\text{#1}}\frac{\T{speed}}{\sqrt{x}}"#]
        for source in sources {
            let compiled = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(compiled).markup.contains(source), source)
            var options = MathLayoutOptions(); options.profile = .openTypeMath
            let outputs = try engine.withLayout(compiled, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            XCTAssertTrue(String(decoding: outputs[0].data, as: UTF8.self).contains("<path"))
            XCTAssertTrue(outputs[0].fonts.contains { $0.postScriptName.hasPrefix("STIXTwoText-") })
        }
    }
    func testStyledAlphabetDigitsRenderAcrossProfiles() throws {
        let engine = MathEngine()
        for command in ["mathit", "mathsfit", "mathfrak", "frak"] {
            for source in ["\\" + command + "{0123456789}", "\\" + command + "{A0z9}_{12}^{34}",
                           "\\frac{\\" + command + "{01}}{\\sqrt{\\" + command + "{23}}}"] {
                let compiled = try engine.compile(source)
                let markup = try engine.presentationMathML(compiled).markup
                XCTAssertTrue(markup.contains(source), source)
                XCTAssertTrue(markup.contains("<mn"), source)
                let face = command == "mathit" ? "Main-Italic" : command == "mathsfit" ? "SansSerif-Italic" : "Fraktur-Regular"
                XCTAssertTrue(markup.contains("data-physical-face=\"" + face + "\""), source)
                for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                    var options = MathLayoutOptions(); options.profile = profile
                    let output = try engine.withLayout(compiled, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                    XCTAssertEqual(output.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                }
            }
        }
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\Digits{\mathfrak{0123456789}}"#, documentID: "digits")])
        let expression = try engine.compile(#"\frac{\Digits}{x}"#, options: options)
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains(#"\frac{\Digits}{x}"#))
        XCTAssertFalse(try engine.svg(expression).isEmpty)
    }

    func testSansAndMonospaceTextUsesPinnedFacesAcrossProfiles() throws {
        let engine = MathEngine()
        for (source, face) in [(#"\textsf{abc 123}"#, "KaTeX_SansSerif-Regular"),
                               (#"\textsf{\textbf{bold}}"#, "KaTeX_SansSerif-Bold"),
                               (#"\textsf{\textit{italic}}"#, "KaTeX_SansSerif-Italic"),
                               (#"\texttt{code 123}"#, "KaTeX_Typewriter-Regular")] {
            let compiled = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(compiled).markup.contains(source))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let outputs = try engine.withLayout(compiled, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                XCTAssertTrue(outputs[0].fonts.contains { $0.postScriptName == face }, "\(source): \(profile)")
                let svg = String(decoding: outputs[0].data, as: UTF8.self)
                XCTAssertTrue(svg.contains("data-font-id=\"katex-0.19.0/" + face.replacingOccurrences(of: "KaTeX_", with: "") + "\""), source)
            }
        }
        var macroOptions = MathCompileOptions()
        macroOptions.macroSet = MathMacroSet([.init(source: #"\def\S{\textsf{abc}}"#, documentID: "caller.sans")])
        let source = #"\frac{\S}{\sqrt{\texttt{code}}}"#
        let expression = try engine.compile(source, options: macroOptions)
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains(source))
        var options = MathLayoutOptions(); options.profile = .openTypeMath
        let svg = try engine.svg(expression, options: options)
        XCTAssertTrue(svg.contains("data-font-id=\"katex-0.19.0/SansSerif-Regular\""))
        XCTAssertTrue(svg.contains("data-font-id=\"katex-0.19.0/Typewriter-Regular\""))
        XCTAssertTrue(svg.contains("data-font-id=\"katex-0.19.0/SansSerif-Regular\" data-font-sha256=\"f36ea897e19f4a2e571d1e900e4e3710e438deb05a842486045ba0a3e616a4ad\" data-glyph=\"64\""))
        let mixed = try engine.compile(#"\mathsfit{0}+\textsf{\textit{abc}}"#)
        let mixedSVG = try engine.svg(mixed, options: options)
        XCTAssertTrue(mixedSVG.contains("katex-0.19.0/SansSerif-Italic"))
    }

    func testUnavailableTextFaceReportsTypedUnsupportedAndRecovers() throws {
        let engine = MathEngine()
        var options = MathLayoutOptions(); options.profile = .openTypeMath
        for command in ["textsf{\\textbf{\\textit{abc}}}", "texttt{\\textbf{abc}}"] {
            let compiled = try engine.compile("\\" + command)
            XCTAssertThrowsError(try engine.svg(compiled, options: options)) { error in
                XCTAssertEqual((error as? MathOutputError)?.kind.rawValue, MathOutputError.Kind.unsupported.rawValue, command)
            }
        }
        let unavailable = try engine.compile(#"\textsf{é}"#)
        XCTAssertThrowsError(try engine.svg(unavailable, options: options)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind.rawValue, MathOutputError.Kind.unsupported.rawValue)
        }
        XCTAssertFalse(try engine.svg(engine.compile(#"\text{recovered}"#), options: options).isEmpty)
    }

    func testTextInOperatorAttachments() throws {
        let engine = MathEngine()
        let expression = try engine.compile(#"\overset{\text{top}}{x}+\xrightarrow{\text{rate}}"#)
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<mover"))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            XCTAssertFalse(try engine.svg(expression, options: options).isEmpty)
        }
    }

}
