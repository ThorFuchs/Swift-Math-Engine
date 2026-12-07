import XCTest
import SwiftMathEngine

final class NamedOperatorBoundaryTests: XCTestCase {
    func testNamedOperatorBoundaryBetweenPlainAndMacroCompilation() throws {
        let engine = MathEngine()
        let source = #"\operatorname{rank}(A)"#
        var plain = MathCompileOptions()
        plain.macros = .disabled
        let expression = try engine.compile(source, options: plain)
        let output = try engine.presentationMathML(expression)
        XCTAssertTrue(output.markup.contains("rank"))
        XCTAssertTrue(output.markup.contains(source))
        let macroExpression = try engine.compile(source)
        let macroOutput = try engine.presentationMathML(macroExpression)
        XCTAssertTrue(macroOutput.markup.contains("rank"))
        XCTAssertTrue(macroOutput.markup.contains(source))
    }
    func testCallerMacroNestedCompositionAndPhysicalOutputs() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\N#1{\operatorname{#1}}"#, documentID: "caller.named")])
        let source = #"\frac{\N{rank}(A)}{\operatorname*{argmax}_{i}}"#
        let expression = try engine.compile(source, options: options)
        XCTAssertEqual(expression.source, source)
        let output = try engine.presentationMathML(expression)
        XCTAssertTrue(output.markup.contains("<mfrac"))
        XCTAssertTrue(output.markup.contains(source))
        XCTAssertFalse(output.markup.contains(#"\def\N"#))
        #if os(macOS) || os(Linux)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let rendered = try engine.withLayout(expression, options: layout, outputs: [.svg, .pdf, .png(pixelsPerPoint: 1)]) { $0 }
            XCTAssertEqual(rendered.map(\.mediaType), ["image/svg+xml", "application/pdf", "image/png"])
            XCTAssertTrue(String(decoding: rendered[0].data, as: UTF8.self).contains("<path"))
            XCTAssertFalse(rendered[0].fonts.isEmpty)
        }
        #endif
    }

    func testCallerDefinitionProvidesNamedOperatorAndLimitControl() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\N#1{\operatorname*{#1}\limits}"#, documentID: "caller.named-limit")])
        let source = #"\N{rank}_{i}"#
        let expression = try engine.compile(source, options: options)
        let result = try engine.presentationMathML(expression)
        XCTAssertTrue(result.markup.contains(source))
        XCTAssertFalse(result.markup.contains(#"\def\N"#))
        XCTAssertTrue(result.markup.contains("rank"))
    }

    func testStarredOperatorScriptPlacementMatchesPlainParser() throws {
        let engine = MathEngine()
        let source = #"\operatorname*{r-*}\limits_i^n"#
        for mode in [MathMode.inline, .display] {
            var plain = MathCompileOptions(); plain.macros = .disabled; plain.mode = mode
            var macro = MathCompileOptions(); macro.mode = mode
            let expected = try engine.presentationMathML(engine.compile(source, options: plain))
            let actual = try engine.presentationMathML(engine.compile(source, options: macro))
            for tag in ["<msubsup", "<munderover", "<munder", "<msub"] {
                XCTAssertEqual(actual.markup.contains(tag), expected.markup.contains(tag), "\(mode): \(tag)")
            }
            XCTAssertTrue(actual.markup.contains(source))
        }
    }

    func testCorePolicyMatchesPlainNamedOperator() throws {
        let engine = MathEngine()
        let source = #"\operatorname{rank}"#
        var plain = MathCompileOptions(); plain.macros = .disabled
        let plainExpression = try engine.compile(source, options: plain)
        let macroExpression = try engine.compile(source)
        let expected = Result { try engine.mathMLCore(plainExpression) }
        let actual = Result { try engine.mathMLCore(macroExpression) }
        switch (expected, actual) {
        case (.success(let left), .success(let right)):
            XCTAssertTrue(left.markup.contains("rank"))
            XCTAssertTrue(right.markup.contains("rank"))
            XCTAssertTrue(right.stylesheet.isEmpty)
        case (.failure(let left as MathOutputError), .failure(let right as MathOutputError)):
            XCTAssertEqual(left.kind.rawValue, right.kind.rawValue)
        default:
            XCTFail("Core policy diverged between plain and macro compilation")
        }
    }

}
