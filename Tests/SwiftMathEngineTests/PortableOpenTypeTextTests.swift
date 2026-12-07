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

    func testUnavailableTextFaceReportsTypedUnsupportedAndRecovers() throws {
        let engine = MathEngine()
        var options = MathLayoutOptions(); options.profile = .openTypeMath
        for command in ["textsf", "texttt"] {
            let compiled = try engine.compile("\\" + command + "{abc}")
            XCTAssertThrowsError(try engine.svg(compiled, options: options)) { error in
                XCTAssertEqual((error as? MathOutputError)?.kind.rawValue, MathOutputError.Kind.unsupported.rawValue, command)
            }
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
