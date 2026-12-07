import XCTest
import RhoeMathModel
import RhoeMathCatalog
import SwiftMathStructural

final class MacroStretchArrowTests: XCTestCase {
    private func request(_ text: String, registry: RegistrySnapshot) throws -> MacroCompileRequest {
        let source = SourceDocument(key: .init(documentID: "arrow-test", revision: 1), text: text, profile: W24Contract.sourceProfile)
        return try .init(compile: .init(sources: .init(primary: source), registry: registry.identity,
                                       mode: .inline, budgets: .init()), selection: .sharedV15)
    }
    func testLabelledArrowsComposeAndExport() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for (source, tag) in [(#"A\xrightarrow{f}B"#, "<mover"), (#"A\xleftarrow[g]{f}B"#, "<munderover"),
                              (#"\def\A#1{\xrightarrow{#1}}\frac{\A{x}}{2}"#, "<mover"),
                              (#"\sqrt{\xrightarrow{f}_{i}^{j}}z"#, "<mover")] {
            let input = try request(source, registry: registry)
            guard case .compiled(let compilation) = try engine.compileMacro(input) else { XCTFail("Expected labelled arrow: \(source)"); continue }
            guard case .exported(let output) = try engine.exportMacro(compilation) else { XCTFail("Expected arrow MathML"); continue }
            XCTAssertTrue(output.markup.contains(tag))
            XCTAssertTrue(output.markup.contains("stretchy=\"true\" minsize=\"3.0em\""))
            let arrow = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.stretchArrowIntent != nil })
            XCTAssertTrue(compilation.inspection.trace.events.contains { if case .stretchArrow(let id, _, _) = $0 { id == arrow.id } else { false } })
            for span in arrow.origin.spans { try input.compile.sources.primary.validate(span) }
            XCTAssertTrue(output.markup.contains(source))
            XCTAssertThrowsError(try ValidatedNotationDocument(compilation.inspection.draft))
        }
    }
    func testInvalidArrowsRefuseAndValidRequestRecovers() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for source in [#"\xrightarrow"#, #"\xleftarrow[lower"#, #"\xrightarrow[below]"#] {
            guard case .rejected = try engine.compileMacro(request(source, registry: registry)) else { return XCTFail(source) }
        }
        guard case .compiled = try engine.compileMacro(request(#"\xrightarrow{f}z"#, registry: registry)) else {
            return XCTFail("Valid request should recover after rejection")
        }
    }
}
