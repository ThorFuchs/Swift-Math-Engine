import XCTest
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathMathML
import SwiftMathStructural

final class MacroFontFractionTests: XCTestCase {
    private func request(_ text: String, registry: RegistrySnapshot, selection: MacroSelection = .sharedV15,
                         mode: MathMode = .inline, budgets: EngineBudgets = .init()) throws -> MacroCompileRequest {
        let source = SourceDocument(key: .init(documentID: "macro-font-fraction", revision: 1),
                                    text: text, profile: W24Contract.sourceProfile)
        return try MacroCompileRequest(compile: .init(sources: .init(primary: source), registry: registry.identity,
                                                      mode: mode, budgets: budgets), selection: selection)
    }

    func testFontCommandsComposeWithFractionsMacrosAndScripts() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle,
                                      presentationPolicy: .structuralW26)
        for text in [#"\mathbf{x}y"#, #"\mathrm{x}y"#, #"\boldsymbol{x}y"#, #"x^\mathbf{y}z"#, #"\sqrt\mathbf{x}y"#,
                     #"\mathbf{\frac{x}{y}}z"#, #"\def\b#1{\mathbf{#1}}\b{x}y"#,
                     #"\mathbf{x{\mathit{y}}z}w"#] {
            let input = try request(text, registry: registry)
            guard case .compiled(let compilation) = try engine.compileMacro(input) else {
                XCTFail("Expected macro-aware font composition: \(text)"); continue
            }
            let draft = compilation.inspection.draft
            XCTAssertTrue(draft.nodes.contains { $0.fontScope != nil }, text)
            XCTAssertTrue(draft.nodes.contains { $0.fontRecipe != nil }, text)
            for node in draft.nodes { for span in node.origin.spans { try input.compile.sources.primary.validate(span) } }
            guard case .exported(let output) = try engine.exportMacro(compilation) else {
                XCTFail("Expected Presentation MathML: \(text)"); continue
            }
            XCTAssertTrue(output.markup.contains("<math"))
        }
    }

    func testPrimaryGeneralizedFractionsComposeAndRetainTheirIntent() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle,
                                      presentationPolicy: .structuralW26)
        let cases: [(String, FeatureFractionCommand)] = [
            (#"\dfrac{1}{\sqrt{x}}y"#, .dfrac), (#"x^\tfrac12y"#, .tfrac),
            (#"\sqrt\binom{n}{k}y"#, .binom), (#"\dbinom{x}{y}"#, .dbinom),
            (#"\tbinom{x}{y}"#, .tbinom), (#"\frac{\dfrac12}3y"#, .dfrac),
            (#"\def\f#1#2{\tfrac{#1}{#2}}\f{x}{y}"#, .tfrac)
        ]
        for mode in [MathMode.inline, .display] {
            for (text, command) in cases {
                let input = try request(text, registry: registry, mode: mode)
                let result = try engine.compileMacro(input)
                guard case .compiled(let compilation) = result else {
                    XCTFail("Expected generalized fraction composition: \(text), got \(result)"); continue
                }
                let draft = compilation.inspection.draft
                let fraction = try XCTUnwrap(draft.nodes.first { $0.generalizedFractionIntent?.command == command }, text)
                let intent = try XCTUnwrap(fraction.generalizedFractionIntent, text)
                let binomial = [.binom, .dbinom, .tbinom].contains(command)
                XCTAssertEqual(intent.thickness.hasBar, !binomial, text)
                XCTAssertEqual(intent.leftDelimiterID, binomial ? "(" : nil, text)
                XCTAssertEqual(intent.rightDelimiterID, binomial ? ")" : nil, text)
                XCTAssertEqual(intent.style, [.dfrac, .dbinom].contains(command) ? .display :
                               [.tfrac, .tbinom].contains(command) ? .text : .inherited, text)
                if text == #"x^\tfrac12y"# {
                    XCTAssertTrue(fraction.origin.spans.allSatisfy { $0.end <= text.utf8.count - 1 })
                    XCTAssertTrue(draft.nodes.contains {
                        if case .atom(let value, _, _, _) = $0.kind { return value == "y" && $0.origin.spans.contains { $0.start == text.utf8.count - 1 } }
                        return false
                    })
                }
                for node in draft.nodes { for span in node.origin.spans { try input.compile.sources.primary.validate(span) } }
                guard case .exported(let output) = try engine.exportMacro(compilation) else {
                    XCTFail("Expected Presentation MathML: \(text)"); continue
                }
                XCTAssertTrue(output.markup.contains("<mfrac"), text)
            }
        }
    }

    func testNestedFontScopesRestoreAndDoNotConsumeFollowingTokens() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle,
                                      presentationPolicy: .structuralW26)
        let input = try request(#"\mathbf{x{\mathit{y}}z}w"#, registry: registry)
        guard case .compiled(let compilation) = try engine.compileMacro(input) else {
            return XCTFail("Nested font scope must compile")
        }
        let atoms = compilation.inspection.draft.nodes.compactMap(\.fontRecipe)
        XCTAssertEqual(atoms.first { $0.source.text == "x" }?.requestedAlphabet, .bold)
        XCTAssertEqual(atoms.first { $0.source.text == "y" }?.requestedAlphabet, .textItalic)
        XCTAssertEqual(atoms.first { $0.source.text == "z" }?.requestedAlphabet, .bold)
        XCTAssertFalse(atoms.contains { $0.source.text == "w" })
        XCTAssertTrue(compilation.inspection.draft.nodes.contains {
            if case .atom(let text, _, _, _) = $0.kind { return text == "w" && $0.fontRecipe == nil }
            return false
        })
    }

    func testArgumentBoundariesHistoricalSelectionsAndRecovery() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle,
                                      presentationPolicy: .structuralW26)
        for text in [#"\frac\sqrt{x}y"#, #"\frac\dfrac12 3"#, #"\dfrac{1}"#, #"x^\mathbf"#,
                     #"x^\boldsymbol{x}"#, #"\mathbf{\sqrt}"#] {
            guard case .rejected = try engine.compileMacro(request(text, registry: registry)) else {
                XCTFail("Expected a malformed or disallowed argument: \(text)"); continue
            }
        }
        for text in [#"\mathbf{x}"#, #"\dfrac12"#] {
            guard case .rejected = try engine.compileMacro(request(text, registry: registry, selection: .sharedV14)) else {
                XCTFail("An older selection unexpectedly admitted \(text)"); continue
            }
        }
        guard case .compiled = try engine.compileMacro(request(#"\mathbf{\dfrac{x}{y}}"#, registry: registry)) else {
            return XCTFail("Valid nested input must recover")
        }
    }
}
