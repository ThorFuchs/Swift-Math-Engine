import XCTest
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathMathML
import SwiftMathStructural

final class CompositionalArgumentTests: XCTestCase {
    private func request(_ text: String, registry: RegistrySnapshot, selection: MacroSelection = .sharedV15,
                         mode: MathMode = .inline, budgets: EngineBudgets = .init()) throws -> MacroCompileRequest {
        let source = SourceDocument(key: .init(documentID: "argument-composition", revision: 1),
                                    text: text, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: source), registry: registry.identity,
                                         mode: mode, budgets: budgets)
        return try MacroCompileRequest(compile: compile, selection: selection)
    }

    func testArgumentPermissionUsesTheOperatorDeclaration() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle,
                                      presentationPolicy: .structuralW26)
        for text in [#"x^\int y"#, #"\sqrt\int y"#] {
            guard case .compiled(let compilation) = try engine.compileMacro(request(text, registry: registry)) else {
                XCTFail("The declared integral is allowed as a primitive argument: \(text)"); continue
            }
            XCTAssertTrue(compilation.inspection.draft.nodes.contains {
                if case .largeOperator(_, let text, _) = $0.kind { return text == "∫" }
                return false
            })
            guard case .exported(let output) = try engine.exportMacro(compilation) else {
                XCTFail("Expected Presentation MathML: \(text)"); continue
            }
            XCTAssertTrue(output.markup.contains("∫"))
        }
    }

    func testPrimitiveTextRespectsMacroScopeAndShadowing() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle,
                                      presentationPolicy: .structuralW26)
        let source = #"\def\unit{\text{m}}{x^\unit}{\def\unit{\text{kg}}x^\unit}x^\unit"#
        let input = try request(source, registry: registry)
        guard case .compiled(let compilation) = try engine.compileMacro(input) else {
            return XCTFail("Expected scoped and shadowed text macros to compile")
        }
        let leaves = compilation.inspection.draft.nodes.compactMap { $0.textIntent?.leafContent?.logicalText }.joined()
        XCTAssertEqual(leaves, "mkgm")
        for node in compilation.inspection.draft.nodes {
            for span in node.origin.spans { try input.compile.sources.primary.validate(span) }
        }
        guard case .exported = try engine.exportMacro(compilation) else {
            return XCTFail("Expected the same scoped compilation to export")
        }
        guard case .rejected = try engine.compileMacro(request(#"{\def\unit{\text{m}}}x^\unit"#, registry: registry)) else {
            return XCTFail("A group-local definition must not escape")
        }
    }

    func testTextCommandsComposeAsPrimitiveArgumentsWithoutConsumingTheNextAtom() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle,
                                      presentationPolicy: .structuralW26)
        let cases = [#"x^\text{kg}y"#, #"x_\textbf{m}y"#, #"\sqrt\text{m}y"#,
                     #"\def\unit{\text{kg}}x^\unit y"#, #"x^\emph{kg}y"#]
        for mode in [MathMode.inline, .display] {
            for text in cases {
                let input = try request(text, registry: registry, mode: mode)
                guard case .compiled(let compilation) = try engine.compileMacro(input) else {
                    XCTFail("Expected text-valued primitive argument: \(text)"); continue
                }
                let draft = compilation.inspection.draft
                XCTAssertEqual(draft.mode, mode)
                guard case .row(let children) = draft.nodes[Int(draft.root.rawValue)].kind,
                      let last = children.last,
                      case .atom(let following, _, _, _) = draft.nodes[Int(last.rawValue)].kind else {
                    XCTFail("Expected a separate following atom: \(text)"); continue
                }
                XCTAssertEqual(following, "y")
                XCTAssertTrue(draft.nodes.contains { $0.textIntent != nil })
                for node in draft.nodes { for span in node.origin.spans { try input.compile.sources.primary.validate(span) } }
                if text.contains(#"\def"#) {
                    XCTAssertTrue(compilation.inspection.trace.generated.contains { $0.spelling == #"\text"# })
                }
                guard case .exported(let output) = try engine.exportMacro(compilation) else {
                    XCTFail("Expected Presentation MathML: \(text)"); continue
                }
                XCTAssertTrue(output.markup.contains("<mtext"), output.markup)
                XCTAssertTrue(output.markup.contains(text.hasPrefix(#"\sqrt"#) ? "<msqrt" : text.contains("_") ? "<msub" : "<msup"))
            }
        }
    }

    func testPrimitiveRestrictionsAndScannedArgumentBoundariesRemainIntact() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle,
                                      presentationPolicy: .structuralW26)
        for text in [#"x^\sqrt{y}"#, #"x^\hat{y}"#, #"x^\sum"#, #"\sqrt\sqrt{x}"#, #"\sqrt\hat{x}"#, #"\sqrt\sum"#,
                     #"\frac\text{a}b"#, #"x^\text{a"#, #"x^\text{a}^2"#] {
            guard case .rejected = try engine.compileMacro(request(text, registry: registry)) else {
                XCTFail("Expected the reference argument rule or syntax to reject: \(text)"); continue
            }
        }
        for selection in [MacroSelection.sharedV1, .sharedV14] {
            guard case .rejected = try engine.compileMacro(request(#"x^\text{kg}"#, registry: registry, selection: selection)) else {
                XCTFail("The historical shared selection must retain its refusal: \(selection)"); continue
            }
        }
        guard case .compiled = try engine.compileMacro(request(#"x^\text{kg}y"#, registry: registry)) else {
            return XCTFail("Valid input must recover after rejected arguments")
        }
    }
}
