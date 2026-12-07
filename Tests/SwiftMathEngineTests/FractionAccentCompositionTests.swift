import XCTest
import SwiftMathEngine

final class FractionAccentCompositionTests: XCTestCase {
    func testExistingFractionFamiliesRemainCompositional() throws {
        let engine = MathEngine()
        let inputs = [#"\frac{1}{\sqrt{x}}"#, #"\dfrac{a}{b}"#, #"\tfrac{a}{b}"#,
                      #"\binom{n}{k}"#, #"\dbinom{n}{k}"#, #"\tbinom{n}{k}"#,
                      #"\genfrac{(}{)}{1pt}{0}{\sqrt{x}}{\frac{a}{b}}"#,
                      #"\cfrac{1}{1+\cfrac{1}{x}}"#, #"{a\over b}+{c\atop d}"#]
        for source in inputs {
            let expression = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<mfrac"), source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                XCTAssertFalse(try engine.svg(expression, options: options).isEmpty, source)
            }
        }
    }

    func testExistingAccentsAndLabelAttachmentsRemainCompositional() throws {
        let engine = MathEngine()
        let inputs = [#"\widehat{x+y}"#, #"\overline{\frac{x}{y}}"#,
                      #"\underline{\sqrt{x}}"#, #"\overbrace{x+y}^{n}"#,
                      #"\underbrace{a+b}_{k}"#, #"\overrightarrow{x+y}"#]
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
