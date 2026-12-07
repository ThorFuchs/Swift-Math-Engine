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
    func testUnavailableAlphabetDigitsReportTypedUnsupported() throws {
        let engine = MathEngine()
        for command in ["mathit", "mathsfit", "mathfrak", "frak"] {
            let compiled = try engine.compile("\\" + command + "{09}")
            var options = MathLayoutOptions(); options.profile = .openTypeMath
            XCTAssertThrowsError(try engine.svg(compiled, options: options)) { error in
                XCTAssertEqual((error as? MathOutputError)?.kind.rawValue, MathOutputError.Kind.unsupported.rawValue, command)
            }
        }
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
