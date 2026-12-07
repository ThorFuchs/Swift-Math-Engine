#if os(macOS) || os(Linux)
import Foundation
import XCTest
import SwiftMathEngine

final class ProductIntegrationTests: XCTestCase {
    func testCallerMacroCompilationFeedsEveryAvailableOutput() throws {
        let engine = MathEngine()
        var compileOptions = MathCompileOptions()
        compileOptions.macroSet = MathMacroSet([
            .init(source: #"\def\half#1{\frac{#1}{2}}"#, documentID: "caller.half")
        ])
        let source = #"\sqrt{\half{x}}"#
        let expression = try engine.compile(source, options: compileOptions)
        XCTAssertEqual(expression.source, source)
        let presentation = try engine.presentationMathML(expression)
        XCTAssertTrue(presentation.markup.contains("<mfrac"))
        XCTAssertTrue(presentation.markup.contains("<msqrt"))
        XCTAssertTrue(presentation.markup.contains(source))
        let core = try engine.mathMLCore(expression)
        XCTAssertTrue(core.markup.contains("<mfrac"))
        XCTAssertTrue(core.markup.contains("<msqrt"))
        XCTAssertTrue(core.markup.contains(source))
        XCTAssertTrue(core.stylesheet.isEmpty)

        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let outputs = try engine.withLayout(expression, options: options,
                                                outputs: [.svg, .png(pixelsPerPoint: 2), .pdf]) { $0 }
            XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            XCTAssertTrue(String(decoding: outputs[0].data, as: UTF8.self).contains("<path"))
            XCTAssertEqual(Array(outputs[1].data.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
            XCTAssertTrue(outputs[2].data.starts(with: Array("%PDF".utf8)))
            XCTAssertFalse(outputs[0].fonts.isEmpty)
            for output in outputs.dropFirst() {
                XCTAssertEqual(output.width, outputs[0].width)
                XCTAssertEqual(output.height, outputs[0].height)
                XCTAssertEqual(output.baseline, outputs[0].baseline)
                XCTAssertEqual(output.fonts, outputs[0].fonts)
            }
        }
        XCTAssertEqual(try engine.presentationMathML(expression).markup, presentation.markup)
    }
}
#endif
