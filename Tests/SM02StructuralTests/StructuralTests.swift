import XCTest
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathMathML
import SwiftMathStructural

final class StructuralTests: XCTestCase {
    func testLiveStagesAndHistoricalRefusals() throws {
        let first = try RegistrySnapshot.firstSlice()
        let engine = StructuralEngine(registry: first)
        for mode in [MathMode.inline, .display] {
            let text = "% 😀\nx^2+\\frac{1}{\\sqrt{x}}"
            let source = SourceDocument(key: .init(documentID: "external-provenance", revision: 1), text: text, profile: .katex019)
            let request = try CompileRequest(sources: .init(primary: source), registry: first.identity, mode: mode)
            guard case .compiled(let notation) = try engine.compile(request) else { return XCTFail("source rejected") }
            XCTAssertTrue(notation.draft.sources.primary.text.utf8.elementsEqual(text.utf8))
            XCTAssertEqual(notation.draft.mode, mode)
            guard case .exported(let bundle) = try engine.export(notation, target: .candidate2025) else { return XCTFail("Core export rejected") }
            XCTAssertTrue(bundle.markup.contains("<math"))
            XCTAssertTrue(bundle.markup.contains("<mfrac"))
            XCTAssertTrue(bundle.markup.contains("<msqrt"))
        }
        let bad = SourceDocument(key: .init(documentID: "bad", revision: 1), text: "\\frac{", profile: .katex019)
        let badRequest = try CompileRequest(sources: .init(primary: bad), registry: first.identity, mode: .inline)
        guard case .rejected(let diagnostics) = try engine.compile(badRequest) else { return XCTFail("malformed source accepted") }
        XCTAssertFalse(diagnostics.isEmpty)
        let good = SourceDocument(key: .init(documentID: "recovery", revision: 2), text: "x+1", profile: .katex019)
        let goodRequest = try CompileRequest(sources: .init(primary: good), registry: first.identity, mode: .inline)
        guard case .compiled = try engine.compile(goodRequest) else { return XCTFail("same engine did not recover") }
        let registry = try RegistrySnapshot.w24EverydaySource()
        let macroEngine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let macroSource = SourceDocument(key: .init(documentID: "macro", revision: 1), text: #"\def\f#1{#1+#1}\f{x}"#, profile: W24Contract.sourceProfile)
        let macroCompile = try CompileRequest(sources: .init(primary: macroSource), registry: registry.identity, mode: .inline)
        let macroRequest = try MacroCompileRequest(compile: macroCompile, selection: .symbolsV1)
        guard case .compiled(let macro) = try macroEngine.compileMacro(macroRequest) else { return XCTFail("macro rejected") }
        guard case .exported(let presentation) = try macroEngine.exportMacro(macro) else { return XCTFail("presentation rejected") }
        XCTAssertTrue(presentation.markup.contains(">x</mi>"))
        guard case .unsupported = try macroEngine.exportMacro(macro, target: .candidate2025) else { return XCTFail("Core incorrectly accepted macro") }
        guard case .unsupported = try macroEngine.export(macro.notation, target: .presentationW23) else { return XCTFail("unauthenticated route accepted macro") }
    }
}
