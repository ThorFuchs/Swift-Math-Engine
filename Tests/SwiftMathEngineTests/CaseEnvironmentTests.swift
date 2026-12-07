import XCTest
import SwiftMathEngine

final class CaseEnvironmentTests: XCTestCase {
    func testDisplayAndRightCasesUseSharedLayoutsAndMacroTrace() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\cell#1{\frac{#1}{2}}"#, documentID: "caller.case")])
        for environment in ["dcases", "rcases", "drcases"] {
            let source = "\\begin{" + environment + #"}\cell{x}&\sqrt{y}\\z&\sum_{i=1}^{n}i\end{"# + environment + "}"
            let expression = try engine.compile(source, options: options)
            let markup = try engine.presentationMathML(expression).markup
            XCTAssertTrue(markup.contains("<mtable"), environment)
            XCTAssertTrue(markup.contains("caller.case"), environment)
            XCTAssertEqual(expression.source, source, environment)
            if environment == "dcases" { XCTAssertTrue(markup.contains("data-delimiter-side=\"left\""), environment) }
            else { XCTAssertTrue(markup.contains("data-delimiter-side=\"right\""), environment) }
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var layout = MathLayoutOptions(); layout.profile = profile
                let outputs = try engine.withLayout(expression, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                XCTAssertGreaterThan(outputs[0].width, 0); XCTAssertGreaterThan(outputs[0].height, 0)
            }
        }
        XCTAssertThrowsError(try engine.compile(#"\begin{rcases}a&b&c\end{rcases}"#))
        XCTAssertThrowsError(try engine.compile(#"\begin{dcases}a\end{rcases}"#))
        XCTAssertNoThrow(try engine.compile(#"\begin{cases}a&b\end{cases}"#))
    }
    func testDisplayCasesUseDisplayStyleInBothProfiles() throws {
        let engine = MathEngine()
        for (text, display) in [("cases", "dcases"), ("rcases", "drcases")] {
            func source(_ name: String) -> String { "\\begin{" + name + #"}\sum_{i=1}^{n}i&x\end{"# + name + "}" }
            let normal = try engine.compile(source(text)), enlarged = try engine.compile(source(display))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let a = try engine.withLayout(normal, options: options, outputs: [.svg]) { $0[0] }
                let b = try engine.withLayout(enlarged, options: options, outputs: [.svg]) { $0[0] }
                XCTAssertGreaterThan(b.height, a.height, display)
            }
        }
    }

}
