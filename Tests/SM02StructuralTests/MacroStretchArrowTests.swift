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
    func testEveryPinnedExtensibleArrowUsesItsMathMLScalarAndTrace() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let arrows: [(String,String)] = [
            ("xleftarrow", "←"), ("xrightarrow", "→"), ("xLeftarrow", "⇐"), ("xRightarrow", "⇒"),
            ("xleftrightarrow", "↔"), ("xLeftrightarrow", "⇔"), ("xhookleftarrow", "↩"), ("xhookrightarrow", "↪"),
            ("xtwoheadleftarrow", "↞"), ("xtwoheadrightarrow", "↠"), ("xleftharpoonup", "↼"), ("xrightharpoonup", "⇀"),
            ("xleftharpoondown", "↽"), ("xrightharpoondown", "⇁"), ("xleftrightharpoons", "⇋"), ("xrightleftharpoons", "⇌"),
            ("xtofrom", "⇄"), ("xmapsto", "↦"), ("xlongequal", "="), ("xrightleftarrows", "⇄"),
            ("xrightequilibrium", "⇌"), ("xleftequilibrium", "⇋")]
        for (name, scalar) in arrows {
            let source = "\\" + name + "[g]{f}z"
            let input = try request(source, registry: registry)
            guard case .compiled(let compilation) = try engine.compileMacro(input),
                  case .exported(let output) = try engine.exportMacro(compilation) else { XCTFail(name); continue }
            XCTAssertTrue(output.markup.contains(">" + scalar + "</mo>"), name)
            XCTAssertTrue(output.markup.contains("<munderover"), name)
            let node = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.stretchArrowIntent != nil })
            XCTAssertTrue(compilation.inspection.trace.events.contains { if case .stretchArrow(let id, _, _) = $0 { id == node.id } else { false } }, name)
        }
    }

    func testCallerArrowMacroPreservesDistinctSourcesAndShadowing() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let primary = SourceDocument(key: .init(documentID: "arrow-expression", revision: 1), text: #"\A{f}"#, profile: W24Contract.sourceProfile)
        let definition = SourceDocument(key: .init(documentID: "arrow-definition", revision: 2), text: #"\def\A#1{\xhookrightarrow{#1}}"#, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: primary, definitions: [definition]), registry: registry.identity, mode: .inline, budgets: .init())
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .compiled(let compilation) = try engine.compileMacro(.init(compile: compile, selection: .sharedV15)) else { return XCTFail("Expected macro-generated arrow") }
        let arrow = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.stretchArrowIntent != nil })
        XCTAssertTrue(arrow.origin.spans.contains { $0.source == primary.key })
        XCTAssertTrue(arrow.origin.spans.contains { $0.source == definition.key })
        XCTAssertTrue(compilation.inspection.trace.events.contains { if case .stretchArrow(let id, _, _) = $0 { id == arrow.id } else { false } })
        let shadowed = #"\def\xmapsto#1{#1+1}\xmapsto{x}"#
        guard case .compiled(let result) = try engine.compileMacro(request(shadowed, registry: registry)) else { return XCTFail("Expected caller shadowing") }
        XCTAssertFalse(result.inspection.draft.nodes.contains { $0.stretchArrowIntent != nil })
    }

}
