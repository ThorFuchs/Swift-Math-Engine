import XCTest
import RhoeMathModel
import RhoeMathCatalog
import SwiftMathStructural

final class TextAlphabetIncrementTests: XCTestCase {
    private func request(_ text: String, registry: RegistrySnapshot, selection: MacroSelection = .sharedV15) throws -> MacroCompileRequest {
        let source = SourceDocument(key: .init(documentID: "text-alphabet", revision: 1), text: text, profile: W24Contract.sourceProfile)
        return try .init(compile: .init(sources: .init(primary: source), registry: registry.identity, mode: .inline, budgets: .init()), selection: selection)
    }

    func testEscapedPunctuationAndExplicitSpacesHaveTextProvenance() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let cases: [(String,String)] = [(#"\%"#, "%"), (#"\$"#, "$"), (#"\{"#, "{"), (#"\}"#, "}"),
                                        (#"\_"#, "_"), ("\\#", "#"), (#"\&"#, "&"),
                                        (#"\ "#, "\u{00a0}"), (#"\space"#, "\u{00a0}"), (#"\nobreakspace"#, "\u{00a0}")]
        for (spelling, expected) in cases {
            let source = #"\text{a"# + spelling + (spelling.hasSuffix("space") ? " " : "") + #"b}z"#
            let input = try request(source, registry: registry)
            guard case .compiled(let compilation) = try engine.compileMacro(input) else { XCTFail("Expected text control: \(spelling)"); continue }
            let leaf = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.textIntent?.leafContent?.logicalText == expected }, spelling)
            XCTAssertEqual(try input.compile.sources.primary.slice(try XCTUnwrap(leaf.origin.spans.first)), spelling)
            XCTAssertTrue(compilation.inspection.trace.events.contains { if case .textLeaf(let id, _, _) = $0 { id == leaf.id } else { false } }, spelling)
            guard case .exported(let output) = try engine.exportMacro(compilation) else { XCTFail(spelling); continue }
            XCTAssertTrue(output.markup.contains(source.replacingOccurrences(of: "&", with: "&amp;")), spelling)
        }
    }

    func testGeneratedTextControlsAndRecovery() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let source = #"\def\P{\%}\textbf{a\P b}"#
        guard case .compiled(let compilation) = try engine.compileMacro(request(source, registry: registry)) else { return XCTFail("Expected generated escaped percent") }
        let leaf = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.textIntent?.leafContent?.logicalText == "%" })
        guard case .generatedLeaf = leaf.textIntent else { return XCTFail("Expected generated contributor identity") }
        XCTAssertThrowsError(try ValidatedNotationDocument(compilation.inspection.draft))
        guard case .rejected = try engine.compileMacro(request(#"\text{a\unknown}"#, registry: registry)) else { return XCTFail("Expected unknown control refusal") }
        guard case .compiled = try engine.compileMacro(request(#"\text{ok}"#, registry: registry)) else { return XCTFail("Expected recovery") }
    }
    func testNamedTextSymbolAliasesMatchPinnedTextRegistry() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let cases: [(String,String)] = [(#"\textdollar"#, "$"), (#"\textunderscore"#, "_"),
            (#"\textbraceleft"#, "{"), (#"\textbraceright"#, "}"), (#"\textless"#, "<"),
            (#"\textgreater"#, ">"), (#"\textbar"#, "|"), (#"\textasciitilde"#, "~"),
            (#"\textbackslash"#, "\\"), (#"\textasciicircum"#, "^"), (#"\lbrack"#, "["), (#"\rbrack"#, "]")]
        for (command, expected) in cases {
            let input = try request(#"\text{"# + command + " }", registry: registry)
            guard case .compiled(let compilation) = try engine.compileMacro(input) else { XCTFail(command); continue }
            let leaf = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.textIntent?.leafContent?.logicalText == expected }, command)
            XCTAssertEqual(try input.compile.sources.primary.slice(try XCTUnwrap(leaf.origin.spans.first)), command)
            guard case .exported = try engine.exportMacro(compilation) else { XCTFail(command); continue }
        }
    }

    func testTextLigaturesRetainExpandedTokenContributors() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let primary = SourceDocument(key: .init(documentID: "ligature-expression", revision: 1), text: #"\text{a-\D b ``c'' `d' z}"#, profile: W24Contract.sourceProfile)
        let definition = SourceDocument(key: .init(documentID: "ligature-definition", revision: 2), text: #"\def\D{-}"#, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: primary, definitions: [definition]), registry: registry.identity, mode: .inline, budgets: .init())
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .compiled(let compilation) = try engine.compileMacro(.init(compile: compile, selection: .sharedV15)) else { return XCTFail("Expected text ligatures") }
        let nodes = compilation.inspection.draft.nodes.filter { $0.origin.recipeID == "macro-text-ligature" }
        XCTAssertEqual(nodes.compactMap { $0.textIntent?.leafContent?.logicalText }, ["–", "“", "”", "‘", "’"])
        let dash = try XCTUnwrap(nodes.first)
        XCTAssertTrue(dash.origin.spans.contains { $0.source == primary.key })
        XCTAssertTrue(dash.origin.spans.contains { $0.source == definition.key })
    }

    func testUnbracedStyledAccentRetainsPrimitiveArgumentIdentity() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let input = try request(#"\text{\'\textbf{ab}x}"#, registry: registry)
        guard case .compiled(let compilation) = try engine.compileMacro(input) else { return XCTFail("Expected primitive accent") }
        let owner = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.origin.recipeID == "macro-text-accent-primitive" })
        guard case .macroAccentPrimitive(.acute, _, let commandID, let openID, let closeID, _, _) = owner.textIntent,
              case .row(let children) = owner.kind, let childID = children.first,
              let child = compilation.inspection.draft.nodes.first(where: { $0.id == childID }),
              case .macroScope(.bold, let childCommand, let childOpen, let childClose, _, _) = child.textIntent else {
            return XCTFail("Missing primitive style identity")
        }
        XCTAssertEqual(commandID, childCommand); XCTAssertEqual(openID, childOpen); XCTAssertEqual(closeID, childClose)
        let following = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.textIntent?.leafContent?.logicalText == "x" })
        XCTAssertFalse(children.contains(following.id), "Following token must stay outside the primitive accent")
        XCTAssertTrue(compilation.inspection.trace.events.contains { if case .textScope(let id, _, _, _, _) = $0 { id == owner.id } else { false } })
    }

    func testNestedTextBracesRetainAuthenticatedScope() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let input = try request(#"\text{\'{a{b}}}"#, registry: registry)
        guard case .compiled(let compilation) = try engine.compileMacro(input) else { return XCTFail("Expected nested text group") }
        let node = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.origin.recipeID == "macro-text-group" })
        guard case .macroTextGroup(_, _, let spans) = node.textIntent else { return XCTFail("Missing text group provenance") }
        XCTAssertEqual(try spans.map { try input.compile.sources.primary.slice($0) }, ["{", "}"])
        XCTAssertTrue(compilation.inspection.trace.events.contains { if case .textScope(let id, _, _, _, _) = $0 { id == node.id } else { false } })
    }

    func testMacroGeneratedGroupedAccentCommandRetainsDefinition() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let primary = SourceDocument(key: .init(documentID: "accent-command-expression", revision: 1), text: #"\text{\A{ab}}"#, profile: W24Contract.sourceProfile)
        let definition = SourceDocument(key: .init(documentID: "accent-command-definition", revision: 2), text: #"\def\A{\textcircled}"#, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: primary, definitions: [definition]), registry: registry.identity, mode: .inline, budgets: .init())
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .compiled(let compilation) = try engine.compileMacro(.init(compile: compile, selection: .sharedV15)) else { return XCTFail("Expected generated accent") }
        let group = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.origin.recipeID == "macro-text-accent-scope" })
        XCTAssertTrue(group.origin.spans.contains { $0.source == primary.key })
        XCTAssertTrue(group.origin.spans.contains { $0.source == definition.key })
    }

    func testGroupedAccentRetainsArgumentAndMacroProvenance() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let primary = SourceDocument(key: .init(documentID: "grouped-expression", revision: 1), text: #"\text{\textcircled{\B}}"#, profile: W24Contract.sourceProfile)
        let definition = SourceDocument(key: .init(documentID: "grouped-definition", revision: 2), text: #"\def\B{ab}"#, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: primary, definitions: [definition]), registry: registry.identity, mode: .inline, budgets: .init())
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .compiled(let compilation) = try engine.compileMacro(.init(compile: compile, selection: .sharedV15)) else { return XCTFail("Expected grouped macro accent") }
        let group = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.origin.recipeID == "macro-text-accent-scope" })
        guard case .macroAccentScope(let command, _, _, _, let spans, _) = group.textIntent else { return XCTFail("Missing accent group") }
        XCTAssertEqual(command, .circled)
        XCTAssertTrue(spans.contains { $0.source == primary.key })
        guard case .row(let children) = group.kind else { return XCTFail("Missing body") }
        XCTAssertEqual(children.count, 2)
        let leaves = compilation.inspection.draft.nodes.filter { children.contains($0.id) }
        XCTAssertTrue(leaves.flatMap(\.origin.spans).contains { $0.source == definition.key })
        XCTAssertTrue(compilation.inspection.trace.events.contains { if case .textScope(let id, _, _, _, _) = $0 { id == group.id } else { false } })
        guard case .exported(let output) = try engine.exportMacro(compilation) else { return XCTFail("Expected grouped accent MathML") }
        XCTAssertTrue(output.markup.contains(primary.text))
    }

    func testCircledMacroKeepsInvocationAndDefinitionSources() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let primary = SourceDocument(key: .init(documentID: "circle-expression", revision: 1), text: #"\text{\C}"#, profile: W24Contract.sourceProfile)
        let definition = SourceDocument(key: .init(documentID: "circle-definition", revision: 2), text: #"\def\C{\textcircled{A}}"#, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: primary, definitions: [definition]), registry: registry.identity, mode: .inline, budgets: .init())
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .compiled(let compilation) = try engine.compileMacro(.init(compile: compile, selection: .sharedV15)) else { return XCTFail("Expected circled macro") }
        let node = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.origin.recipeID == "macro-text-accent" })
        guard case .macroAccentLeaf(let command, _, _, let spans, let logical) = node.textIntent else { return XCTFail("Missing accent identity") }
        XCTAssertEqual(command, .circled)
        XCTAssertEqual(Array(logical.utf8), Array("A\u{20dd}".utf8))
        XCTAssertTrue(spans.contains { $0.source == primary.key })
        XCTAssertTrue(spans.contains { $0.source == definition.key })
        XCTAssertTrue(compilation.inspection.trace.events.contains { if case .textLeaf(let id, _, _) = $0 { id == node.id } else { false } })
    }

    func testCombiningTextLeafRetainsOriginalUTF8Span() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let source = "\\text{a\u{301}}"
        let input = try request(source, registry: registry)
        guard case .compiled(let compilation) = try engine.compileMacro(input) else { return XCTFail("Expected decomposed text") }
        let node = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.textIntent?.leafContent?.logicalText.utf8.elementsEqual("a\u{301}".utf8) == true })
        let span = try XCTUnwrap(node.origin.spans.first)
        XCTAssertEqual(Array(try input.compile.sources.primary.slice(span).utf8), Array("a\u{301}".utf8))
        XCTAssertEqual(span.end - span.start, 3)
    }

    func testTextAccentRetainsConsumedCommandAndMacroContributors() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let primary = SourceDocument(key: .init(documentID: "accent-expression", revision: 1), text: #"\text{\'{\E}}"#, profile: W24Contract.sourceProfile)
        let definition = SourceDocument(key: .init(documentID: "accent-definition", revision: 2), text: #"\def\E{e}"#, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: primary, definitions: [definition]), registry: registry.identity, mode: .inline, budgets: .init())
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .compiled(let compilation) = try engine.compileMacro(.init(compile: compile, selection: .sharedV15)) else { return XCTFail("Expected macro accent") }
        let node = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.origin.recipeID == "macro-text-accent" })
        guard case .macroAccentLeaf(let command, _, _, let spans, let logical) = node.textIntent else { return XCTFail("Missing accent identity") }
        XCTAssertEqual(command, .acute)
        XCTAssertEqual(Array(logical.utf8), Array("e\u{301}".utf8))
        XCTAssertTrue(spans.contains { $0.source == primary.key })
        XCTAssertTrue(spans.contains { $0.source == definition.key })
        XCTAssertTrue(compilation.inspection.trace.events.contains { if case .textLeaf(let id, _, _) = $0 { id == node.id } else { false } })
        guard case .exported(let output) = try engine.exportMacro(compilation) else { return XCTFail("Expected MathML") }
        XCTAssertTrue(output.markup.contains(primary.text.replacingOccurrences(of: "'", with: "&apos;")))
    }

    func testNestedMathInTextRetainsTransitionsAndComposition() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for source in [#"\text{mass $x^2$ kg}"#, #"\text{a \(\frac{1}{2}\) b}"#,
                       #"\def\M{$x^2$}\text{value \M end}"#, #"\text{a $\textbf{x}$ b}"#] {
            let input = try request(source, registry: registry)
            guard case .compiled(let compilation) = try engine.compileMacro(input) else { XCTFail(source); continue }
            let transition = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.origin.recipeID == "macro-text-math-transition" }, source)
            XCTAssertTrue(compilation.inspection.trace.events.contains { if case .textMathTransition(let id, _, _, _) = $0 { id == transition.id } else { false } }, source)
            for span in transition.origin.spans { try input.compile.sources.primary.validate(span) }
            guard case .exported(let output) = try engine.exportMacro(compilation) else { XCTFail(source); continue }
            XCTAssertTrue(output.markup.contains(source), source)
            XCTAssertThrowsError(try ValidatedNotationDocument(compilation.inspection.draft))
        }
        for source in [#"\text{a $x}"#, #"\text{a \(x}"#, #"\text{a $x} y$"#] {
            guard case .rejected = try engine.compileMacro(request(source, registry: registry)) else { XCTFail(source); continue }
        }
        guard case .compiled = try engine.compileMacro(request(#"\text{a $x$ b}"#, registry: registry)) else { return XCTFail("Expected recovery") }
    }

    func testCallerDefinedMathTransitionRetainsBothSources() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let primary = SourceDocument(key: .init(documentID: "caller-expression", revision: 1), text: #"\text{a \M b}"#, profile: W24Contract.sourceProfile)
        let definition = SourceDocument(key: .init(documentID: "caller-definition", revision: 2), text: #"\def\M{$x^2$}"#, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: primary, definitions: [definition]), registry: registry.identity, mode: .inline, budgets: .init())
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        guard case .compiled(let compilation) = try engine.compileMacro(.init(compile: compile, selection: .sharedV15)) else { return XCTFail("Expected caller-defined text math") }
        let node = try XCTUnwrap(compilation.inspection.draft.nodes.first { $0.origin.recipeID == "macro-text-math-transition" })
        XCTAssertTrue(node.origin.spans.contains { $0.source == primary.key })
        XCTAssertTrue(node.origin.spans.contains { $0.source == definition.key })
        XCTAssertTrue(compilation.inspection.trace.events.contains { if case .textMathTransition(let id, _, _, _) = $0 { id == node.id } else { false } })
    }

    func testOlderSelectionDoesNotAdmitNewTextControlsOrTransitions() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        for source in [#"\text{\%}"#, #"\text{\textless}"#, #"\text{a $x$ b}"#] {
            guard case .rejected = try engine.compileMacro(request(source, registry: registry, selection: .sharedV14)) else { return XCTFail(source) }
        }
    }

    func testMathFontInheritanceAndTextMathResetAreScoped() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let engine = StructuralEngine(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let source = #"\mathbf{\text{a $x$ b}}y"#
        let input = try request(source, registry: registry)
        guard case .compiled(let compilation) = try engine.compileMacro(input) else { return XCTFail(source) }
        let scopes = compilation.inspection.draft.nodes.compactMap { $0.textIntent?.scopeContent }
        XCTAssertTrue(scopes.contains { $0.command == .text && $0.effectiveStyle.inheritedMathFont == .bold })
        let x = try XCTUnwrap(compilation.inspection.draft.nodes.first { if case .atom(let text, .identifier, _, _) = $0.kind { text == "x" } else { false } })
        XCTAssertNil(x.fontRecipe, "Math nested inside text resets its enclosing font")
        let y = try XCTUnwrap(compilation.inspection.draft.nodes.first { if case .atom(let text, .identifier, _, _) = $0.kind { text == "y" } else { false } })
        XCTAssertNil(y.fontRecipe, "Font scope must end before the following atom")
        guard case .exported(let output) = try engine.exportMacro(compilation) else { return XCTFail("Expected presentation MathML") }
        XCTAssertTrue(output.markup.contains("font-weight:bold"))
        guard case .compiled(let reset) = try engine.compileMacro(request(#"\mathbf{\textit{abc}}"#, registry: registry)) else { return XCTFail("Explicit text style must clear the math font") }
        XCTAssertTrue(reset.inspection.draft.nodes.compactMap { $0.textIntent?.scopeContent }.contains { $0.command == .italic && $0.effectiveStyle.inheritedMathFont == nil })
    }

}
