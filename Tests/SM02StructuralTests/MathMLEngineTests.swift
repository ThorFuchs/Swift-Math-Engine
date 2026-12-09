import XCTest
import SwiftMathCatalog
import SwiftMathMathML
import SwiftMathStructural

/// The single public profile: standard grammar first, macro grammar on rejection.
final class MathMLEngineTests: XCTestCase {
    private func standardRoute(_ tex: String, mode: MathMode) throws -> (StructuralEngine, CompileRequest) {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let source = SourceDocument(key: .init(documentID: "mathml", revision: 0), text: tex, profile: .katex0191)
        return (engine, try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: mode))
    }

    func testStandardSourceMatchesTheStandardRoute() throws {
        let tex = #"x^2+\frac{1}{\sqrt{x}}"#
        for mode in [MathMode.inline, .display] {
            let document = try MathMLEngine().render(tex, mode: mode)
            XCTAssertTrue(document.markup.contains("<math"))
            XCTAssertTrue(document.markup.contains("<mfrac"))
            XCTAssertTrue(document.markup.contains("<msqrt"))
            XCTAssertFalse(document.stylesheet.isEmpty)

            let (engine, request) = try standardRoute(tex, mode: mode)
            guard case .compiled(let notation) = try engine.compile(request),
                  case .exported(let bundle) = try engine.export(notation, target: .presentationW23) else {
                return XCTFail("standard route rejected an ordinary source")
            }
            XCTAssertEqual(document.markup, bundle.markup)
            XCTAssertEqual(document.stylesheet, bundle.css)
        }
    }

    func testSourceRejectedByTheStandardGrammarFallsBackToTheMacroGrammar() throws {
        let tex = #"\def\f#1{#1+#1}\f{x}"#
        let (engine, request) = try standardRoute(tex, mode: .inline)
        guard case .rejected = try engine.compile(request) else {
            return XCTFail("fixture no longer exercises the fallback: the standard grammar accepts it")
        }
        let document = try MathMLEngine().render(tex)
        XCTAssertTrue(document.markup.contains("<math"))
        XCTAssertTrue(document.markup.contains(">x</mi>"))
    }

    func testSourceRejectedByBothGrammarsReportsBoth() {
        XCTAssertThrowsError(try MathMLEngine().render(#"\frac{"#)) { error in
            guard let failure = error as? MathMLFailure else { return XCTFail("unexpected error \(error)") }
            XCTAssertEqual(failure.stage, .source)
            XCTAssertFalse(failure.diagnostics.isEmpty)
        }
    }
}
