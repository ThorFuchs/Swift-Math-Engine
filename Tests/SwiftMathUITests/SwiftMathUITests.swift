import XCTest
import SwiftMathEngine
import SwiftMathUI

final class SwiftMathUITests: XCTestCase {
    @MainActor func testCompiledExpressionCreatesView() throws {
        let expression = try MathEngine().compile("x+1")
        _ = MathView(expression: expression)
    }
}

extension SwiftMathUITests {
    func testSharedNativeOutputsFromCallerMacro() throws {
        let engine = MathEngine()
        var compileOptions = MathCompileOptions()
        compileOptions.macroSet = MathMacroSet([.init(source: #"\def\half#1{\frac{#1}{2}}"#, documentID: "caller")])
        let expression = try engine.compile(#"\sqrt{\half{x}}"#, options: compileOptions)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions()
            options.profile = profile
            let artifacts = try engine.withLayout(
                expression, options: options, outputs: [.svg, .pdf, .png(pixelsPerPoint: 1)]
            ) { $0 }
            XCTAssertEqual(artifacts.map(\.mediaType), ["image/svg+xml", "application/pdf", "image/png"])
            XCTAssertTrue(String(decoding: artifacts[0].data, as: UTF8.self).contains("<path"))
            XCTAssertTrue(artifacts[1].data.starts(with: Array("%PDF".utf8)))
            XCTAssertEqual(Array(artifacts[2].data.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
            XCTAssertEqual(artifacts[0].fonts, artifacts[1].fonts)
        }
    }
}
