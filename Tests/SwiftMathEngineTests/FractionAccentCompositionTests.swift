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

    func testRecursiveFractionMetadataIsParsedButNotRendered() throws {
        let engine = MathEngine()
        let examples = [#"\genfrac{\sqrt{x}}{}{0pt}{}{a}{b}"#,
                        #"\genfrac{\frac{1}{\sqrt{x}}}{\sqrt{z}}{0pt}{1}{a}{b}"#,
                        #"\genfrac{a+b}{}{0pt}{}{a}{b}"#]
        for source in examples {
            let value = try engine.compile(source)
            XCTAssertEqual(value.source, source)
            let markup = try engine.presentationMathML(value).markup
            XCTAssertTrue(markup.contains("<mfrac"))
            XCTAssertFalse(markup.contains("<msqrt"), source)
            XCTAssertFalse(markup.contains(">x</mi>"), source)
        }
        var compile = MathCompileOptions()
        compile.macroSet = MathMacroSet([.init(source:#"\def\D#1{\sqrt{#1}}"#, documentID:"metadata.definition")])
        let source = #"\genfrac{\D{x}}{}{0pt}{}{\sqrt{a}}{b}+c"#
        let value = try engine.compile(source, options:compile)
        let markup = try engine.presentationMathML(value).markup
        XCTAssertTrue(markup.contains("metadata.definition"))
        XCTAssertTrue(markup.contains("<msqrt")); XCTAssertFalse(markup.contains(">x</mi>"))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let outputs = try engine.withLayout(value, options:options, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
            XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
        }
    }

    func testFractionMetadataBoundariesMacrosAndRecovery() throws {
        let engine = MathEngine()
        let visible = try engine.compile(#"\def\L{(}\def\R{)}\genfrac{\L}{\R}{0pt}{}{a}{b}"#)
        let visibleMarkup = try engine.presentationMathML(visible).markup
        XCTAssertTrue(visibleMarkup.contains(">(") && visibleMarkup.contains(">)"), "Actual delimiter atoms must remain visible")
        let nestedGroup = try engine.compile(#"\genfrac{{(}}{{)}}{0pt}{}{a}{b}"#)
        let nestedMarkup = try engine.presentationMathML(nestedGroup).markup
        XCTAssertFalse(nestedMarkup.contains(">(") || nestedMarkup.contains(">)"), "An authored inner group is not a delimiter atom")
        let scoped = try engine.compile(#"\def\v{q}\genfrac{\def\v{z}\sqrt{\v}}{}{0pt}{}{a}{b}+\v"#)
        let scopedMarkup = try engine.presentationMathML(scoped).markup
        XCTAssertTrue(scopedMarkup.contains(">q</mi>")); XCTAssertFalse(scopedMarkup.contains(">z</mi>"))
        let global = try engine.compile(#"\def\v{q}\genfrac{\gdef\v{z}\sqrt{\v}}{}{0pt}{}{a}{b}+\v"#)
        let globalMarkup = try engine.presentationMathML(global).markup
        XCTAssertTrue(globalMarkup.contains(">z</mi>")); XCTAssertFalse(globalMarkup.contains(">q</mi>"))
        for source in [#"\genfrac{(}{)}{0pt}{}{a}{b}"#, #"\genfrac{}{}{0pt}{}{a}{b}"#,
                       #"\def\L{(}\def\R{)}\genfrac{\L}{\R}{0pt}{}{a}{b}"#,
                       #"\genfrac{\genfrac{\sqrt{x}}{}{0pt}{}{1}{2}}{}{0pt}{}{a}{b}"#] {
            XCTAssertNoThrow(try engine.compile(source), source)
        }
        XCTAssertThrowsError(try engine.compile(#"\genfrac{\sqrt}{}{0pt}{}{a}{b}"#)) { error in
            guard let failure = error as? MathCompilationError else { return XCTFail("Expected a typed syntax diagnostic") }
            XCTAssertTrue(failure.diagnostics.contains { $0.code.rawValue == "invalidSyntax" && !$0.ranges.isEmpty })
        }
        for source in [#"\genfrac{\sqrt}{}{0pt}{}{a}{b}"#,
                       #"\genfrac{\def\v{z}\sqrt{\v}}{}{0pt}{}{a}{b}+\v"#] {
            XCTAssertThrowsError(try engine.compile(source), source)
        }
        var limited = MathCompileOptions(); limited.limits.nodes = 6
        XCTAssertThrowsError(try engine.compile(#"\genfrac{\sqrt{\frac{x}{y}}}{}{0pt}{}{a}{b}"#, options:limited))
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
                XCTAssertFalse(try engine.svg(expression, options: options).isEmpty, source)
            }
        }
    }
    func testWideArrowCompositionUsesSharedVectorOnBothProfiles() throws {
        let engine = MathEngine()
        var compile = MathCompileOptions()
        compile.macroSet = MathMacroSet([.init(source: #"\def\vecarg#1{\overrightarrow{#1}}"#, documentID: "caller.arrow")])
        for source in [#"\vecarg{x}"#, #"\vecarg{\frac{x+1}{\sqrt{y}}}^{2}"#,
                       #"\underrightarrow{x+y}"#, #"\overleftrightarrow{x+y}"#, #"\underleftrightarrow{x+y}"#] {
            let expression = try engine.compile(source, options:compile)
            XCTAssertEqual(expression.source, source)
            let mathML = try engine.presentationMathML(expression).markup
            if source.contains("vecarg") { XCTAssertTrue(mathML.contains("caller.arrow")) }
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let outputs = try engine.withLayout(expression, options:options, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            }
        }
    }

}
