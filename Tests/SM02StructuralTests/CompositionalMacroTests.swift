import XCTest
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathMathML
import SwiftMathStructural

final class CompositionalMacroTests: XCTestCase {
    private func request(_ text: String, registry: RegistrySnapshot, selection: MacroSelection = .sharedV15,
                         mode: MathMode = .inline, budgets: EngineBudgets = .init()) throws -> MacroCompileRequest {
        let source = SourceDocument(key: .init(documentID: "compositional-macro", revision: 1),
                                    text: text, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: source), registry: registry.identity,
                                         mode: mode, budgets: budgets)
        return try MacroCompileRequest(compile: compile, selection: selection)
    }

    func testFractionAsPrimitiveRootBodyComposesWithMacrosScriptsAndFences() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle,
                                      presentationPolicy: .structuralW26)
        let inputs = [#"\sqrt\frac12"#, #"\sqrt\frac{x_1}{\sqrt{y}}"#,
                      #"\def\f#1#2{\frac{#1}{#2}}\sqrt\f12"#,
                      #"\left(\sqrt\frac12\right)^2"#, #"\sum_{\sqrt\frac12}^{n}"#]
        for mode in [MathMode.inline, .display] {
            for text in inputs {
                let input = try request(text, registry: registry, mode: mode)
                guard case .compiled(let compilation) = try engine.compileMacro(input) else {
                    XCTFail("Expected macro-aware composition: \(text)"); continue
                }
                let draft = compilation.inspection.draft
                XCTAssertEqual(draft.mode, mode)
                XCTAssertTrue(draft.nodes.contains { node in
                    guard case .radical(let body, _) = node.kind else { return false }
                    if case .fraction = draft.nodes[Int(body.rawValue)].kind { return true }
                    return false
                }, "The fraction must be the radical's actual body")
                for node in draft.nodes {
                    for span in node.origin.spans { try input.compile.sources.primary.validate(span) }
                }
                if text.contains(#"\def"#) {
                    XCTAssertTrue(compilation.inspection.trace.generated.contains { $0.spelling == #"\frac"# })
                    XCTAssertFalse(compilation.inspection.trace.expansions.isEmpty)
                }
                guard case .exported(let output) = try engine.exportMacro(compilation) else {
                    XCTFail("Expected Presentation MathML: \(text)"); continue
                }
                XCTAssertTrue(output.markup.contains("<msqrt"))
                XCTAssertTrue(output.markup.contains("<mfrac"))
            }
        }
    }

    func testFractionAsScriptArgumentUsesTheSamePrimitiveRule() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle,
                                      presentationPolicy: .structuralW26)
        for (text, isUpper) in [(#"x^\frac12"#, true), (#"x_\frac12"#, false)] {
            guard case .compiled(let compilation) = try engine.compileMacro(request(text, registry: registry)) else {
                XCTFail("Expected a fraction-valued script: \(text)"); continue
            }
            let draft = compilation.inspection.draft
            guard case .scripts(_, let lower, let upper, _) = draft.nodes[Int(draft.root.rawValue)].kind,
                  let script = isUpper ? upper : lower,
                  case .fraction = draft.nodes[Int(script.rawValue)].kind else {
                XCTFail("Expected the fraction to be the script itself: \(text)"); continue
            }
            guard case .exported(let output) = try engine.exportMacro(compilation) else {
                XCTFail("Expected Presentation MathML: \(text)"); continue
            }
            XCTAssertTrue(output.markup.contains(isUpper ? "<msup" : "<msub"))
            XCTAssertTrue(output.markup.contains("<mfrac"))
        }
    }

    func testExtendedStructureSelectionAlsoAcceptsPrimitiveFractions() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry)
        for selection in [MacroSelection.structuresV2, .sharedV15] {
            guard case .compiled(let compilation) = try engine.compileMacro(
                request(#"\sqrt\frac12"#, registry: registry, selection: selection)) else {
                XCTFail("Expected primitive fraction under \(selection)"); continue
            }
            let draft = compilation.inspection.draft
            guard case .radical(let body, nil) = draft.nodes[Int(draft.root.rawValue)].kind,
                  case .fraction = draft.nodes[Int(body.rawValue)].kind else {
                XCTFail("Expected a fraction directly inside the radical"); continue
            }
        }
    }

    func testPrimitiveRootCompositionRejectsIncompleteArgumentsAndRecovers() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle,
                                      presentationPolicy: .structuralW26)
        for text in [#"\sqrt\frac1"#, #"\sqrt\frac{a}"#, #"x^\sqrt{y}"#,
                     #"\frac\frac12 3"#, #"\sqrt[2]\frac12"#, #"x^\frac12^3"#] {
            guard case .rejected(let diagnostics) = try engine.compileMacro(request(text, registry: registry)) else {
                XCTFail("Expected malformed or disallowed primitive argument to reject: \(text)"); continue
            }
            XCTAssertFalse(diagnostics.isEmpty)
        }
        guard case .rejected(let limited) = try engine.compileMacro(request(#"\sqrt\frac12"#, registry: registry,
                                                                             budgets: .init(tokens: 2))) else {
            return XCTFail("A low token budget must reject the nested source")
        }
        XCTAssertTrue(limited.contains { $0.code == .resourceExhausted })
        guard case .compiled = try engine.compileMacro(request(#"\sqrt\frac12"#, registry: registry)) else {
            return XCTFail("A valid request must recover after rejection")
        }
        guard case .rejected = try engine.compileMacro(request(#"\sqrt\frac12"#, registry: registry, selection: .structuresV1)) else {
            return XCTFail("The original braced-only macro selection must remain unchanged")
        }
    }
}
