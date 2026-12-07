import XCTest
import SwiftMathEngine

final class FractionAccentCompositionTests: XCTestCase {
    func testExistingFractionFamiliesRemainCompositional() throws {
        let engine = MathEngine()
        let inputs = [#"\frac{1}{\sqrt{x}}"#, #"\dfrac{a}{b}"#, #"\tfrac{a}{b}"#,
                      #"\binom{n}{k}"#, #"\dbinom{n}{k}"#, #"\tbinom{n}{k}"#,
                      #"\genfrac{(}{)}{1pt}{0}{\sqrt{x}}{\frac{a}{b}}"#,
                      #"\cfrac{1}{1+\cfrac{1}{x}}"#, #"{a\over b}+{c\atop d}"#,
                      #"{a\choose b}"#, #"{a\above1pt b}"#, #"{a\brace b}+{c\brack d}"#]
        for source in inputs {
            let expression = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<mfrac"), source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                XCTAssertFalse(try engine.svg(expression, options: options).isEmpty, source)
            }
        }
    }

    func testCompositeFractionDelimiterHasTypedRefusalAndRecovery() throws {
        let engine = MathEngine()
        let source = #"\genfrac{\sqrt{x}}{}{0pt}{}{a}{b}"#
        XCTAssertThrowsError(try engine.compile(source)) { error in
            guard let failure = error as? MathCompilationError else { return XCTFail("Expected a typed compilation diagnostic") }
            XCTAssertTrue(failure.diagnostics.contains { $0.code.rawValue == "unsupportedFeature" && !$0.ranges.isEmpty })
        }
        XCTAssertNoThrow(try engine.compile(#"\genfrac{(}{)}{0pt}{}{a}{b}"#))
    }

    func testExistingAccentsAndLabelAttachmentsRemainCompositional() throws {
        let engine = MathEngine()
        let inputs = [#"\widehat{x+y}"#, #"\overline{\frac{x}{y}}"#,
                      #"\underline{\sqrt{x}}"#, #"\overbrace{x+y}^{n}"#,
                      #"\underbrace{a+b}_{k}"#, #"\overrightarrow{x+y}"#,
                      #"\overset{a}{=}"#, #"\underset{b}{=}"#, #"\stackrel{c}{=}"#]
        for source in inputs {
            let expression = try engine.compile(source)
            let markup = try engine.presentationMathML(expression).markup
            XCTAssertTrue(markup.contains("<mover") || markup.contains("<munder"), source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                if source == #"\overrightarrow{x+y}"# && profile == .openTypeMath {
                    XCTAssertThrowsError(try engine.svg(expression, options: options)) { error in
                        let diagnostics = (error as? MathOutputError)?.diagnostics ?? []
                        XCTAssertTrue(diagnostics.contains { $0.code.rawValue == "unsupportedFeature" && $0.message.contains("active joint below minimum overlap") })
                    }
                } else { XCTAssertFalse(try engine.svg(expression, options: options).isEmpty, source) }
            }
        }
    }
}
