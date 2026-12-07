import XCTest
import RhoeMathModel
import RhoeMathCatalog
import SwiftMathStructural

final class MacroOperatorFamilyTests: XCTestCase {
    private func request(_ text: String, registry: RegistrySnapshot, selection: MacroSelection = .sharedV15,
                         mode: MathMode = .display) throws -> MacroCompileRequest {
        let source = SourceDocument(key: .init(documentID: "operator-family", revision: 1), text: text, profile: W24Contract.sourceProfile)
        return try .init(compile: .init(sources: .init(primary: source), registry: registry.identity,
                                       mode: mode, budgets: .init()), selection: selection)
    }

    func testNamedFunctionWithLimitsUsesAuthenticatedMacroTrace() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for source in [#"\operatornamewithlimits{rank}_{i}z"#,
                       #"\def\N#1{\operatornamewithlimits{#1}}\frac{\N{rank}_i}{x}z"#] {
            let input = try request(source, registry: registry)
            guard case .compiled(let compilation) = try engine.compileMacro(input) else {
                XCTFail("Expected named operator: \(source)"); continue
            }
            let owner = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.operatorIntent?.definitionID == #"\operatornamewithlimits"# })
            XCTAssertTrue(owner.origin.expansions.isEmpty)
            XCTAssertTrue(compilation.inspection.trace.events.contains {
                if case .namedOperator(let id, _, let star, _) = $0 { return id == owner.id && star == nil }
                return false
            })
            for span in owner.origin.spans { try input.compile.sources.primary.validate(span) }
            guard case .exported(let output) = try engine.exportMacro(compilation) else { XCTFail("Missing MathML"); continue }
            XCTAssertTrue(output.markup.contains(source))
        }
    }

    func testPinnedReferenceRefusesDisplaylimitsAndRecovers() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .rejected = try engine.compileMacro(request(#"\sum\displaylimits_i"#, registry: registry)) else {
            return XCTFail("Pinned KaTeX parser does not recognize displaylimits")
        }
        guard case .compiled = try engine.compileMacro(request(#"\sum\limits_i"#, registry: registry)) else {
            return XCTFail("Expected recovery after refused control")
        }
    }
    func testPinnedCompoundNamedOperatorsComposeAndRetainOrigins() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for name in [#"\limsup"#, #"\liminf"#, #"\injlim"#, #"\projlim"#, #"\argmin"#, #"\argmax"#, #"\plim"#] {
            for source in [name + #"_{i} x"#, #"\def\N{"# + name + #"}\frac{\N_i}{x}z"#] {
                let input = try request(source, registry: registry)
                guard case .compiled(let compilation) = try engine.compileMacro(input) else {
                    XCTFail("Expected compound operator: \(source)"); continue
                }
                let node = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.operatorIntent?.definitionID == name })
                XCTAssertEqual(node.origin.expansions.first?.operatorDefinition?.macroName, name)
                XCTAssertTrue(compilation.inspection.trace.events.contains {
                    if case .compoundOperator(let owner, _, _) = $0 { return owner == node.id }; return false
                })
                for span in node.origin.spans { try input.compile.sources.primary.validate(span) }
                guard case .exported(let output) = try engine.exportMacro(compilation) else { XCTFail("Missing MathML"); continue }
                XCTAssertTrue(output.markup.contains(source))
                XCTAssertThrowsError(try ValidatedNotationDocument(compilation.inspection.draft))
            }
        }
    }

    func testStackedAttachmentsComposeWithMacrosAndScripts() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for (source, tag) in [(#"\overset{a}{=}x"#, "<mover"), (#"\underset{i}{\sum}x"#, "<munder"),
                              (#"\stackrel{a}{=}x"#, "<mover"),
                              (#"\def\S#1#2{\overset{#1}{#2}}\frac{\S{a}{=}}{x}z"#, "<mover")] {
            let input = try request(source, registry: registry)
            guard case .compiled(let compilation) = try engine.compileMacro(input) else {
                XCTFail("Expected attachment: \(source)"); continue
            }
            guard case .exported(let output) = try engine.exportMacro(compilation) else { XCTFail("Missing MathML"); continue }
            XCTAssertTrue(output.markup.contains(tag), source)
            XCTAssertTrue(output.markup.contains(source), source)
            for node in compilation.inspection.draft.nodes { for span in node.origin.spans { try input.compile.sources.primary.validate(span) } }
            XCTAssertThrowsError(try ValidatedNotationDocument(compilation.inspection.draft))
        }
    }

    func testStackedAttachmentClassesTraceAndRefusals() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for (source, expected) in [(#"\overset{a}{+}x"#, AtomClass.binary), (#"\overset{a}{=}x"#, .relation),
                                   (#"\underset{a}{x}y"#, .ordinary), (#"\stackrel{a}{x}y"#, .relation)] {
            let input = try request(source, registry: registry)
            guard case .compiled(let compilation) = try engine.compileMacro(input) else { XCTFail(source); continue }
            let script = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.stackedAttachmentIntent != nil })
            XCTAssertEqual(script.stackedAttachmentIntent?.atomClass, expected, source)
            XCTAssertTrue(compilation.inspection.trace.events.contains { if case .stackedAttachment = $0 { true } else { false } })
            for span in script.origin.spans { try input.compile.sources.primary.validate(span) }
        }
        for source in [#"\overset{a}"#, #"\underset{x}{"#, #"x^\stackrel{a}{b}"#, #"\overset{a}{b}\limits_i"#] {
            guard case .rejected = try engine.compileMacro(request(source, registry: registry)) else { XCTFail("Expected rejection: \(source)"); continue }
        }
        guard case .rejected = try engine.compileMacro(request(#"\overset{a}{b}"#, registry: registry, selection: .sharedV14)) else {
            return XCTFail("Older selection must preserve its refusal")
        }
        guard case .compiled = try engine.compileMacro(request(#"\stackrel{a}{=}x"#, registry: registry)) else {
            return XCTFail("Valid request should recover")
        }
    }

    func testCompoundOperatorHelperShadowingIsScopedToItsActualDependencies() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let unrelated = #"\def\mathop#1{#1}\argmax_i"#
        guard case .compiled = try engine.compileMacro(request(unrelated, registry: registry)) else {
            return XCTFail("An unrelated helper override must not disable argmax")
        }
        let required = #"\def\mathop#1{#1}\plim_i"#
        guard case .rejected = try engine.compileMacro(request(required, registry: registry)) else {
            return XCTFail("An overridden plim helper cannot be silently ignored")
        }
    }

}
