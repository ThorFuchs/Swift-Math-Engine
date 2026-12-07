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
        XCTAssertThrowsError(try engine.compile("\\text{\\'{}}"))
        XCTAssertThrowsError(try engine.compile("\\text{\\'{ab}}"))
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
    func testUnavailableMappingsRefuseAndDoNotPoisonNextRequest() throws {
        let engine = MathEngine()
        let degree = try engine.compile("\\text{\\textdegree}")
        var katex = MathLayoutOptions(); katex.profile = .kaTeXCompatible
        XCTAssertThrowsError(try engine.svg(degree, options: katex)) { error in
            guard let output = error as? MathOutputError else { return XCTFail("Expected typed output error") }
            XCTAssertTrue(output.diagnostics.contains { $0.code.rawValue == "unsupportedFeature" })
        }
        XCTAssertThrowsError(try engine.compile("\\text{q\u{301}}"))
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
