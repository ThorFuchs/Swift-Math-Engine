import XCTest
import SwiftMathML

/// Failures name the command or character as KaTeX does, without the engine's
/// internal vocabulary.
final class DiagnosticWordingTests: XCTestCase {
    private func diagnostic(_ tex: String) -> Diagnostic? {
        do { _ = try MathMLEngine().render(tex); return nil } catch {
            return (error as? FormulaFailure)?.diagnostics.first
        }
    }

    func testUndefinedCommandsAreKaTeXsUndefinedControlSequence() {
        for (tex, name) in [(#"\foo"#, #"\foo"#), (#"x+\text{\nope}"#, #"\nope"#), (#"\sqrtx"#, #"\sqrtx"#)] {
            let d = diagnostic(tex)
            XCTAssertEqual(d?.message, "Undefined control sequence: " + name, tex)
            XCTAssertEqual(d?.code, .invalidSyntax, tex)
        }
    }

    func testKnownCommandsInTheWrongModeAndUnknownCharactersAreNamed() {
        XCTAssertEqual(diagnostic(#"\text{\frac12}"#)?.message, #"\frac is not supported in text mode"#)
        XCTAssertEqual(diagnostic(#"\text{試}"#)?.message, "Unsupported character in text mode: 試 (U+8A66)")
        XCTAssertEqual(diagnostic(#"\text{試}"#)?.code, .unsupportedFeature)
    }

    func testMessagesCarryNoInternalVocabulary() throws {
        let jargon = try NSRegularExpression(pattern: #"\b[WE][0-9]{2}\b|registry|released|selection|slice"#)
        for tex in [#"\foo"#, #"\text{試}"#, #"\begin{aligned}a\\[-3mm]b\end{aligned}"#, #"\begin{foo}a\end{foo}"#] {
            let message = diagnostic(tex)?.message ?? ""
            XCTAssertFalse(message.isEmpty, tex)
            XCTAssertNil(jargon.firstMatch(in: message, range: NSRange(message.startIndex..., in: message)), message)
        }
    }
}
