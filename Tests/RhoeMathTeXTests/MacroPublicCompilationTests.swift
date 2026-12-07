import XCTest
import Foundation
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathTeX

final class MacroPublicCompilationTests: XCTestCase {
    func testExplicitSharedSourceAuthenticatesActualDotsBraceAndAuthoredText() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        for source in [#"\underbrace{x_1+\cdots+x_n}_{S}"#, #"\overbrace{a+\cdots+a}^{n\text{ terms}}"#] {
            let prior = try request(source)
            guard case .rejected = try compiler.compileMacro(.init(compile: prior.compile, selection: .builtinsV1)) else {
                return XCTFail("Frozen macro selection unexpectedly changed")
            }
            guard case .compiled(let result) = try compiler.compileMacro(.init(compile: prior.compile, selection: .sharedV1)) else {
                return XCTFail("Shared source rejected: \(source)")
            }
            let inspected = result.inspection
            XCTAssertEqual(inspected.draft.producer, .compatibilityCompiler(revision: MacroCompilationContract.sharedCompilerProducer))
            XCTAssertTrue(inspected.trace.events.contains { if case .centeredDots = $0 { true } else { false } })
            XCTAssertTrue(inspected.trace.events.contains { if case .decoration = $0 { true } else { false } })
            XCTAssertEqual(inspected.trace.events.contains { if case .textScope = $0 { true } else { false } }, source.contains(#"\text"#))
            let decoded = try JSONDecoder().decode(MacroCompilationInspection.self, from: JSONEncoder().encode(inspected))
            XCTAssertThrowsError(try ValidatedNotationDocument(decoded.draft))
        }
        guard case .rejected = try compiler.compileMacro(.init(compile: request(#"\cdots,"#).compile, selection: .sharedV1)) else {
            return XCTFail("Unimplemented generated trailing spacing must reject")
        }
        for source in [#"\text{\TextOrMath{a}{b}}"#, #"\def\a{x}\text{\a}"#] {
            guard case .rejected = try compiler.compileMacro(.init(compile: request(source).compile, selection: .sharedV1)) else {
                return XCTFail("Text-mode control must not use the math-only macro branch")
            }
        }
        guard case .compiled = try compiler.compileMacro(.init(compile: request("x").compile, selection: .sharedV1)) else {
            return XCTFail("Fresh shared request did not recover")
        }
    }
    func testAliasTraceRetainsAssignmentInvocationAndDefinition() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let source = #"\let\B = \A\def\A{z}\B"#
        let primary = SourceDocument(key:.init(documentID:"alias.main", revision:1), text:source, profile:W24Contract.sourceProfile)
        let definition = SourceDocument(key:.init(documentID:"alias.caller", revision:1), text:#"\def\A{x}"#, profile:W24Contract.sourceProfile)
        let compile = try CompileRequest(sources:.init(primary:primary, definitions:[definition]), registry:registry.identity, mode:.inline)
        let olderSource = SourceDocument(key:.init(documentID:"alias.old", revision:1), text:#"\def\A{x}\let\B=\A\B"#, profile:W24Contract.sourceProfile)
        let older = try CompileRequest(sources:.init(primary:olderSource), registry:registry.identity, mode:.inline)
        guard case .rejected = try TeXCompiler(registry:registry).compileMacro(.init(compile:older, selection:.sharedV14)) else { return XCTFail("Historical selection unexpectedly accepted alias assignment") }
        guard case .compiled(let value) = try TeXCompiler(registry:registry).compileMacro(.init(compile:compile, selection:.sharedV15)) else { return XCTFail("Expected actual alias compilation") }
        let trace = value.inspection.trace
        let event = try XCTUnwrap(trace.events.first { if case .aliasAssignment = $0 { true } else { false } })
        guard case .aliasAssignment(let command, _, let target, let sourceID, _, let syntax, _, _, false) = event else { return XCTFail("Missing alias event") }
        func spelling(_ id: UInt32) -> String? { trace.originals.first { $0.id == id }?.spelling }
        XCTAssertEqual(spelling(command), "\\let"); XCTAssertEqual(spelling(target), "\\B"); XCTAssertEqual(spelling(sourceID), "\\A")
        XCTAssertTrue(syntax.contains { spelling($0) == "=" })
        let rendered = value.inspection.draft.nodes.filter { $0.origin.spans.contains { $0.source.documentID == "alias.caller" } }
        XCTAssertTrue(rendered.contains { $0.origin.spans.contains { $0.source.documentID == "alias.main" && $0.start == 0 } })
        XCTAssertEqual(try JSONDecoder().decode(MacroCompilationInspection.self, from:JSONEncoder().encode(value.inspection)), value.inspection)
    }

    func testCapturedTokenAliasAuthenticatesAssignmentAndInvocation() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let source = #"\let\F=\frac\def\frac#1#2{#1}\F{x}{y}"#
        let document = SourceDocument(key:.init(documentID:"alias.token", revision:1), text:source, profile:W24Contract.sourceProfile)
        let compile = try CompileRequest(sources:.init(primary:document), registry:registry.identity, mode:.inline)
        guard case .compiled(let value) = try TeXCompiler(registry:registry).compileMacro(.init(compile:compile, selection:.sharedV15)) else { return XCTFail("Expected captured primitive") }
        let trace = value.inspection.trace
        let assignment = try XCTUnwrap(trace.events.first { if case .tokenAliasAssignment = $0 { true } else { false } })
        guard case .tokenAliasAssignment(_, _, let target, let rhs, let captured, _, _, false, _, false) = assignment else { return XCTFail("Missing token assignment") }
        XCTAssertEqual(rhs, captured)
        func spelling(_ id: UInt32) -> String? { trace.originals.first { $0.id == id }?.spelling }
        XCTAssertEqual(spelling(target), "\\F"); XCTAssertEqual(spelling(rhs), "\\frac")
        let expansion = try XCTUnwrap(trace.events.first { if case .tokenAliasExpansion = $0 { true } else { false } })
        guard case .tokenAliasExpansion(let invocation, let output, let original, let contributors, false, _) = expansion else { return XCTFail("Missing captured emission") }
        XCTAssertEqual(spelling(invocation), "\\F"); XCTAssertEqual(original, rhs)
        XCTAssertTrue(contributors.contains(rhs)); XCTAssertTrue(contributors.contains(target))
        let generated = try XCTUnwrap(trace.generated.first { $0.id == output })
        XCTAssertEqual(generated.spelling, "\\frac")
        guard case .capturedToken(let actual, let sourceID, let ids) = generated.origin else { return XCTFail("Missing captured origin") }
        XCTAssertEqual(actual, invocation); XCTAssertEqual(sourceID, rhs); XCTAssertEqual(ids, contributors)
        XCTAssertTrue(value.inspection.draft.nodes.contains { $0.origin.spans.contains { $0.source == document.key && $0.start == 0 } })
        XCTAssertEqual(try JSONDecoder().decode(MacroCompilationInspection.self, from:JSONEncoder().encode(value.inspection)), value.inspection)
    }

    func testFractionMetadataTreesKeepLiveTraceAndSourceIdentity() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let primary = SourceDocument(key:.init(documentID:"metadata.main", revision:3),
            text:#"\genfrac{\D{x}}{}{0pt}{}{a}{b}"#, profile:W24Contract.sourceProfile)
        let definition = SourceDocument(key:.init(documentID:"metadata.definition", revision:2),
            text:#"\def\D#1{\sqrt{#1}}"#, profile:W24Contract.sourceProfile)
        let compile = try CompileRequest(sources:.init(primary:primary, definitions:[definition]), registry:registry.identity, mode:.inline)
        let request = try MacroCompileRequest(compile:compile, selection:.sharedV15)
        guard case .compiled(let value) = try TeXCompiler(registry:registry).compileMacro(request) else { return XCTFail("Expected actual recursive compilation") }
        let result = value.inspection
        let transient = try XCTUnwrap(result.trace.transientNodes)
        let arguments = try XCTUnwrap(result.trace.transientArguments)
        XCTAssertEqual(arguments.map(\.role), [.leftDelimiter, .rightDelimiter])
        let removed = Set(transient.map(\.id)), visible = Set(result.draft.nodes.map(\.id))
        XCTAssertTrue(removed.isDisjoint(with:visible))
        XCTAssertTrue(arguments.allSatisfy { removed.contains($0.root) && visible.contains($0.owner) })
        XCTAssertTrue(transient.contains { if case .radical = $0.kind { true } else { false } })
        XCTAssertTrue(result.trace.events.contains { event in
            if case .structure(let node, _, _) = event { return removed.contains(node) }; return false
        })
        let fraction = try XCTUnwrap(result.draft.nodes.first { $0.generalizedFractionIntent?.command == .genfrac })
        let origins = try XCTUnwrap(fraction.generalizedFractionIntent?.macroProvenance?.parsedDelimiterOrigins)
        XCTAssertEqual(origins.count, 2)
        XCTAssertTrue(origins[0].spans.contains { $0.source.documentID == "metadata.definition" })
        XCTAssertTrue(origins[0].spans.contains { $0.source.documentID == "metadata.main" })
        XCTAssertTrue(fraction.origin.spans.contains { $0.source.documentID == "metadata.definition" })
    }

    func testTextModeBuiltinTraceAndHistoricalBoundary() throws {
        let source = #"\text{\TextOrMath{A}{B} $\TextOrMath{C}{x}$}"#
        let registry = try RegistrySnapshot.w24EverydaySource()
        let document = SourceDocument(key:.init(documentID:"text-mode-choice", revision:1), text:source, profile:W24Contract.sourceProfile)
        let compile = try CompileRequest(sources:.init(primary:document), registry:registry.identity, mode:.inline)
        let compiler = TeXCompiler(registry:registry)
        guard case .rejected = try compiler.compileMacro(.init(compile:compile, selection:.sharedV14)) else { return XCTFail("Earlier text builtin boundary changed") }
        guard case .compiled(let value) = try compiler.compileMacro(.init(compile:compile, selection:.sharedV15)) else { return XCTFail("Expected text-mode choice") }
        let trace = value.inspection.trace
        XCTAssertTrue(trace.events.contains { if case .builtinChoiceText(_, _, _, 1, _) = $0 { true } else { false } })
        let textChoice = try XCTUnwrap(trace.events.first { if case .builtinChoiceText = $0 { true } else { false } })
        guard case .builtinChoiceText(let invocation, let first, let second, _, _) = textChoice else { return XCTFail("Missing text choice") }
        func spelling(_ id: UInt32) -> String? { trace.originals.first { $0.id == id }?.spelling }
        XCTAssertEqual(spelling(invocation), "\\TextOrMath")
        XCTAssertEqual(first.tokenIDs.compactMap(spelling).joined(), "A")
        XCTAssertEqual(second.tokenIDs.compactMap(spelling).joined(), "B")
        XCTAssertTrue(trace.events.contains { if case .builtinChoice(_, _, _, 2, _) = $0 { true } else { false } })
        XCTAssertEqual(try JSONDecoder().decode(MacroCompilationInspection.self, from:JSONEncoder().encode(value.inspection)), value.inspection)
    }

    func testIgnoredTextProvideKeepsItsConsumedDeclaration() throws {
        let source = #"\def\A{q}\text{\providecommand{\A}[1]{bad#1}\A}"#
        let registry = try RegistrySnapshot.w24EverydaySource()
        let document = SourceDocument(key:.init(documentID:"ignored-provide", revision:1), text:source, profile:W24Contract.sourceProfile)
        let compile = try CompileRequest(sources:.init(primary:document), registry:registry.identity, mode:.inline)
        guard case .compiled(let value) = try TeXCompiler(registry:registry).compileMacro(.init(compile:compile, selection:.sharedV15)) else { return XCTFail("Expected no-op provide-command") }
        let trace = value.inspection.trace
        let event = try XCTUnwrap(trace.events.first { if case .ignoredProvide = $0 { true } else { false } })
        guard case .ignoredProvide(let primitive, let name, let declaration, let arity, let body, _) = event else { return XCTFail("Missing declaration") }
        func spelling(_ id: UInt32) -> String? { trace.originals.first { $0.id == id }?.spelling }
        XCTAssertEqual(spelling(primitive), "\\providecommand"); XCTAssertEqual(spelling(name), "\\A")
        XCTAssertEqual(declaration.tokenIDs, [name]); XCTAssertTrue(arity.contains { spelling($0) == "1" })
        XCTAssertTrue(body.tokenIDs.contains { spelling($0) == "#" })
        XCTAssertEqual(try JSONDecoder().decode(MacroCompilationInspection.self, from:JSONEncoder().encode(value.inspection)), value.inspection)
    }

    private func request(_ source: String, revision: UInt64 = 1) throws -> MacroCompileRequest {
        let document = SourceDocument(key: .init(documentID: "public-macro", revision: revision), text: source, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: document), registry: RegistrySnapshot.w24EverydaySource().identity, mode: .inline)
        return try MacroCompileRequest(compile: compile, selection: .symbolsV1)
    }
    func testMacroDisplayTraceRetainsTokenAuthority() throws {
        let source = #"\def\Env{align*}\begin{\Env}x&=y\end{\Env}"#
        let registry = try RegistrySnapshot.w24EverydaySource()
        let document = SourceDocument(key: .init(documentID: "display-trace", revision: 1), text: source, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: .display)
        let request = try MacroCompileRequest(compile: compile, selection: .sharedV15)
        guard case .compiled(let compilation) = try TeXCompiler(registry: registry).compileMacro(request) else { return XCTFail("Expected macro-aware display compilation") }
        let inspected = compilation.inspection
        let tables = inspected.draft.nodes.compactMap { node -> (NotationNode, TableIntent)? in
            if case .table(_, let intent) = node.kind, intent.environment == .alignStar { return (node, intent) }
            return nil
        }
        let (table, intent) = try XCTUnwrap(tables.first)
        XCTAssertEqual(tables.count, 1)
        let provenance = try XCTUnwrap(intent.displayProvenance)
        XCTAssertEqual(provenance.macroBound, true)
        XCTAssertTrue(table.origin.spans.contains(provenance.beginName))
        XCTAssertTrue(table.origin.spans.contains(provenance.endName))
        XCTAssertTrue(inspected.trace.events.contains { if case .matrix(let node, _, _, _, _, _, _) = $0 { return node == table.id }; return false })
        XCTAssertEqual(inspected.trace.expansions.count, 2)
        let decoded = try JSONDecoder().decode(MacroCompilationInspection.self, from: JSONEncoder().encode(inspected))
        XCTAssertThrowsError(try ValidatedNotationDocument(decoded.draft))
    }

    func testEquationStartPreservesLegacyRequestEncoding() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let document = SourceDocument(key: .init(documentID: "equation-start", revision: 1), text: "x", profile: W24Contract.sourceProfile)
        let legacy = try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: .display)
        let legacyData = try JSONEncoder().encode(legacy)
        XCTAssertFalse(String(decoding: legacyData, as: UTF8.self).contains("startingEquationNumber"))
        XCTAssertEqual(try JSONDecoder().decode(CompileRequest.self, from: legacyData), legacy)
        let configured = try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: .display, startingEquationNumber: 7)
        XCTAssertEqual(try JSONDecoder().decode(CompileRequest.self, from: JSONEncoder().encode(configured)), configured)
        XCTAssertThrowsError(try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: .display, startingEquationNumber: 0))
    }

    func testStandaloneSuppressionRetainsGeneratedControlTrace() throws {
        let source = #"\def\S{\notag}x\S+1"#
        let registry = try RegistrySnapshot.w24EverydaySource()
        let document = SourceDocument(key:.init(documentID:"standalone-suppression", revision:1), text:source, profile:W24Contract.sourceProfile)
        let compile = try CompileRequest(sources:.init(primary:document), registry:registry.identity, mode:.display)
        guard case .rejected = try TeXCompiler(registry:registry).compileMacro(.init(compile:compile, selection:.sharedV14)) else { return XCTFail("Historical selection must retain its suppression boundary") }
        guard case .compiled(let compilation) = try TeXCompiler(registry:registry).compileMacro(.init(compile:compile, selection:.sharedV15)) else { return XCTFail("Expected standalone suppression") }
        let inspected = compilation.inspection
        let event = try XCTUnwrap(inspected.trace.events.first { if case .standaloneSuppression = $0 { true } else { false } })
        guard case .standaloneSuppression(let node, let body, let controls, nil) = event else { return XCTFail("Invalid standalone binding") }
        XCTAssertEqual(controls.count, 1)
        let control = try XCTUnwrap(inspected.trace.generated.first { $0.id == controls[0] })
        XCTAssertEqual(control.spelling, "\\notag")
        XCTAssertTrue(inspected.trace.expansions.contains { $0.outputIDs.contains(control.id) })
        let wrapper = try XCTUnwrap(inspected.draft.nodes.first { $0.id == node })
        guard case .row(let children) = wrapper.kind else { return XCTFail("Expected zero-geometry row") }
        XCTAssertEqual(children, [body]); XCTAssertEqual(wrapper.origin.recipeID, "macro-standalone-suppression")
        XCTAssertTrue(wrapper.origin.spans.contains { $0.start == source.utf8.count - 4 })
        XCTAssertThrowsError(try ValidatedNotationDocument(inspected.draft))
        XCTAssertEqual(try JSONDecoder().decode(MacroCompilationInspection.self, from:JSONEncoder().encode(inspected)), inspected)
    }

    func testDiscardedTrailingSuppressionRetainsActualToken() throws {
        let source = #"\begin{align}x&=1\\\notag\end{align}"#
        let registry = try RegistrySnapshot.w24EverydaySource()
        let document = SourceDocument(key: .init(documentID: "trailing-suppression", revision: 1), text: source, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: .display)
        guard case .compiled(let compilation) = try TeXCompiler(registry: registry).compileMacro(.init(compile: compile, selection: .sharedV15)) else {
            return XCTFail("Expected actual suppressed trailing row")
        }
        let inspected = compilation.inspection
        let tables = inspected.draft.nodes.compactMap { node -> ([[NodeID]], TableIntent)? in
            if case .table(let rows, let intent) = node.kind { return (rows, intent) }; return nil
        }
        let (rows, table) = try XCTUnwrap(tables.first)
        XCTAssertEqual(rows.count, 1)
        let suppression = try XCTUnwrap(table.rowSuppressions.first)
        XCTAssertEqual(suppression.row, 1); XCTAssertEqual(suppression.discardedTrailing, true)
        XCTAssertTrue(inspected.trace.originals.contains { $0.id == suppression.tokenIDs[0] && $0.spelling == #"\notag"# })
        XCTAssertThrowsError(try ValidatedNotationDocument(inspected.draft))
    }

    func testMacroEnclosureRetainsItsActualCommandAndArgument() throws {
        let source = #"\def\D#1{\xcancel{#1}}\D{\frac{x}{2}}"#
        let registry = try RegistrySnapshot.w24EverydaySource()
        let document = SourceDocument(key: .init(documentID: "cancel-trace", revision: 1), text: source, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: .inline)
        guard case .compiled(let compilation) = try TeXCompiler(registry: registry).compileMacro(.init(compile: compile, selection: .sharedV15)) else {
            return XCTFail("Expected macro-generated cancellation")
        }
        let inspected = compilation.inspection
        let owner = try XCTUnwrap(inspected.draft.nodes.first { $0.presentationIntent?.enclosure == .xcancel })
        let command = try XCTUnwrap(owner.presentationIntent?.commandTokenID)
        XCTAssertTrue(inspected.trace.generated.contains { $0.id == command && $0.spelling == #"\xcancel"# })
        XCTAssertTrue(inspected.trace.events.contains { if case .structure(let node, let token, _) = $0 { return node == owner.id && token == command }; return false })
        let decoded = try JSONDecoder().decode(MacroCompilationInspection.self, from: JSONEncoder().encode(inspected))
        XCTAssertThrowsError(try ValidatedNotationDocument(decoded.draft))
    }

    func testMacroFboxRetainsItsRealCommand() throws {
        let source = #"\def\B#1{\fbox{#1}}\B{A}"#
        let registry = try RegistrySnapshot.w24EverydaySource()
        let document = SourceDocument(key: .init(documentID: "fbox-trace", revision: 1), text: source, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: .inline)
        guard case .compiled(let compilation) = try TeXCompiler(registry: registry).compileMacro(.init(compile: compile, selection: .sharedV15)) else {
            return XCTFail("Expected macro-generated fbox")
        }
        let inspected = compilation.inspection
        let box = try XCTUnwrap(inspected.draft.nodes.first { $0.presentationIntent?.usesForegroundBorder == true })
        let command = try XCTUnwrap(box.presentationIntent?.commandTokenID)
        XCTAssertTrue(inspected.trace.generated.contains { $0.id == command && $0.spelling == #"\fbox"# })
        XCTAssertTrue(inspected.trace.events.contains { if case .structure(let node, let token, _) = $0 { return node == box.id && token == command }; return false })
        let decoded = try JSONDecoder().decode(MacroCompilationInspection.self, from: JSONEncoder().encode(inspected))
        XCTAssertThrowsError(try ValidatedNotationDocument(decoded.draft))
    }

    func testArrayStretchTraceRetainsDefinitionAndExpandedTokens() throws {
        let source = #"\def\S{1.5}\def\arraystretch{\S}\begin{matrix}a\\b\end{matrix}"#
        let registry = try RegistrySnapshot.w24EverydaySource()
        let document = SourceDocument(key: .init(documentID: "stretch-trace", revision: 1), text: source, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: .inline)
        guard case .compiled(let compilation) = try TeXCompiler(registry: registry).compileMacro(.init(compile: compile, selection: .sharedV15)) else {
            return XCTFail("Expected macro-expanded arraystretch")
        }
        let inspected = compilation.inspection
        let events = inspected.trace.events.compactMap { event -> (UInt32, UInt32, [UInt32])? in
            if case .tableStretch(let owner, let definition, let tokens, _) = event { return (owner, definition, tokens) }; return nil
        }
        let (_, _, tokens) = try XCTUnwrap(events.first)
        XCTAssertEqual(events.count, 1); XCTAssertGreaterThan(tokens.count, 2)
        XCTAssertTrue(inspected.trace.generated.contains { tokens.contains($0.id) && $0.spelling == "1" })
        let stretch = inspected.draft.nodes.compactMap { node -> TableStretch? in
            if case .table(_, let intent) = node.kind { return intent.stretch }; return nil
        }.first
        XCTAssertEqual(try XCTUnwrap(stretch).value, 1.5)
        XCTAssertThrowsError(try ValidatedNotationDocument(inspected.draft))
    }

    func testMacroSubstackRetainsActualCommandAndArgumentTokens() throws {
        let source = #"\def\S{\substack{a\\b}}\S+x"#
        let registry = try RegistrySnapshot.w24EverydaySource()
        let document = SourceDocument(key: .init(documentID: "substack-trace", revision: 1), text: source, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: .inline)
        guard case .compiled(let compilation) = try TeXCompiler(registry: registry).compileMacro(.init(compile: compile, selection: .sharedV15)) else {
            return XCTFail("Expected macro-generated substack")
        }
        let inspected = compilation.inspection
        let events = inspected.trace.events.compactMap { event -> (UInt32, [UInt32], [UInt32])? in
            if case .substack(_, let command, let arguments, let separators, _) = event { return (command, arguments, separators) }
            return nil
        }
        let (command, arguments, separators) = try XCTUnwrap(events.first)
        XCTAssertEqual(events.count, 1); XCTAssertEqual(arguments.count, 2); XCTAssertEqual(separators.count, 1)
        XCTAssertTrue(inspected.trace.generated.contains { $0.id == command && $0.spelling == #"\substack"# })
        let decoded = try JSONDecoder().decode(MacroCompilationInspection.self, from: JSONEncoder().encode(inspected))
        XCTAssertThrowsError(try ValidatedNotationDocument(decoded.draft))
    }

    func testStandaloneTagRetainsGeneratedCommandAuthority() throws {
        let source = #"\def\T{\tag*{Q}}\frac{x}{2}\T"#
        let registry = try RegistrySnapshot.w24EverydaySource()
        let document = SourceDocument(key: .init(documentID: "standalone-tag", revision: 1), text: source, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: .display)
        guard case .compiled(let compilation) = try TeXCompiler(registry: registry).compileMacro(.init(compile: compile, selection: .sharedV15)) else {
            return XCTFail("Expected standalone macro-generated tag")
        }
        let inspected = compilation.inspection
        let tables = inspected.draft.nodes.compactMap { node -> TableIntent? in
            if case .table(_, let intent) = node.kind, intent.standaloneTag == true { return intent }
            return nil
        }
        let table = try XCTUnwrap(tables.first)
        XCTAssertEqual(tables.count, 1)
        XCTAssertNil(table.displayProvenance)
        guard case .explicit(let command, let star?) = try XCTUnwrap(table.rowTags.first).kind else { return XCTFail("Expected explicit starred tag") }
        XCTAssertTrue(inspected.trace.generated.contains { $0.id == command && $0.spelling == #"\tag"# })
        XCTAssertTrue(inspected.trace.generated.contains { $0.id == star && $0.spelling == "*" })
        let decoded = try JSONDecoder().decode(MacroCompilationInspection.self, from: JSONEncoder().encode(inspected))
        XCTAssertThrowsError(try ValidatedNotationDocument(decoded.draft))
    }

    func testEquationTagsRetainMacroAndSuppressionSources() throws {
        let source = #"\def\T{\tag*{Q}}\begin{align}x&=1\T\\y&=2\notag\\z&=3\end{align}"#
        let registry = try RegistrySnapshot.w24EverydaySource()
        let document = SourceDocument(key: .init(documentID: "equation-source", revision: 1), text: source, profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: .display, startingEquationNumber: 7)
        guard case .compiled(let compilation) = try TeXCompiler(registry: registry).compileMacro(.init(compile: compile, selection: .sharedV15)) else {
            return XCTFail("Expected actual equation-tag compilation")
        }
        let inspected = compilation.inspection
        let tables = inspected.draft.nodes.compactMap { node -> TableIntent? in
            if case .table(_, let intent) = node.kind, intent.authoredEnvironmentName == "align" { return intent }
            return nil
        }
        let table = try XCTUnwrap(tables.first)
        XCTAssertEqual(table.rowTags.count, 2)
        guard case .explicit(let command, let star?) = table.rowTags[0].kind else { return XCTFail("Expected starred manual tag") }
        XCTAssertTrue(inspected.trace.generated.contains { $0.id == command && $0.spelling == #"\tag"# })
        XCTAssertTrue(inspected.trace.generated.contains { $0.id == star && $0.spelling == "*" })
        XCTAssertEqual(table.rowTags[1].kind, .automatic(7))
        XCTAssertEqual(table.rowSuppressions.count, 1)
        XCTAssertEqual(table.rowSuppressions[0].row, 1)
        XCTAssertTrue(inspected.trace.originals.contains { $0.id == table.rowSuppressions[0].tokenIDs[0] && $0.spelling == #"\notag"# })
        XCTAssertFalse(table.rowTags[0].origin.spans.isEmpty)
        let decoded = try JSONDecoder().decode(MacroCompilationInspection.self, from: JSONEncoder().encode(inspected))
        XCTAssertThrowsError(try ValidatedNotationDocument(decoded.draft))
    }

    func testPublicMacroCompilationRetainsActualTraceAndRejectsDecodedAuthority() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        let input = try request("\\def\\f#1{#1+#1}\\f{x}")
        guard case .compiled(let compilation) = try compiler.compileMacro(input) else { return XCTFail("Expected actual macro parse") }
        let inspection = compilation.inspection
        XCTAssertEqual(inspection.request, input)
        XCTAssertEqual(inspection.trace.generated.map(\.spelling), ["x", "+", "x"])
        XCTAssertEqual(inspection.trace.expansions.count, 1)
        XCTAssertEqual(inspection.trace.expansions[0].outputIDs, inspection.trace.generated.map(\.id))
        let atomTexts = inspection.draft.nodes.compactMap { node -> String? in if case .atom(let text, _, _, _) = node.kind { text } else { nil } }
        XCTAssertEqual(atomTexts, ["x", "+", "x"])
        XCTAssertThrowsError(try ValidatedNotationDocument(inspection.draft))
        let encoded = try JSONEncoder().encode(inspection)
        let decoded = try JSONDecoder().decode(MacroCompilationInspection.self, from: encoded)
        XCTAssertEqual(decoded, inspection)
        XCTAssertThrowsError(try ValidatedNotationDocument(decoded.draft))
        guard case .rejected = try compiler.compile(input.compile) else { return XCTFail("Old source route must stay frozen") }
    }
    func testRejectedMacroDoesNotLeakAndNextRequestSucceeds() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        guard case .rejected = try compiler.compileMacro(request("\\def\\f#1{#1^2}\\f{x}")) else { return XCTFail("Unmigrated script must reject") }
        guard case .compiled(let result) = try compiler.compileMacro(request("\\def\\f{x}\\f", revision: 2)) else { return XCTFail("Fresh request should recover") }
        XCTAssertEqual(result.inspection.trace.expansions.count, 1)
        XCTAssertEqual(result.request.compile.sources.primary.key.revision, 2)
    }
    func testRecursiveMacroReportsBudgetAndRecovers() throws {
        let registry = try RegistrySnapshot.w24EverydaySource()
        let source = SourceDocument(key: .init(documentID: "macro-budget", revision: 1), text: "\\def\\f{\\f}\\f", profile: W24Contract.sourceProfile)
        let compile = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .inline, budgets: .init(expansionSteps: 3))
        let compiler = TeXCompiler(registry: registry)
        guard case .rejected(let diagnostics) = try compiler.compileMacro(MacroCompileRequest(compile: compile, selection: .symbolsV1)) else { return XCTFail("Recursive macro must reject") }
        XCTAssertTrue(diagnostics.contains { $0.code == .resourceExhausted })
        guard case .compiled = try compiler.compileMacro(request("x")) else { return XCTFail("A fresh request must recover") }
    }

    func testExplicitMacroScriptsPreserveGeneratedMarkerAndSource() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        let previous = try request("\\def\\f#1{#1^2}\\f{y}")
        guard case .rejected = try compiler.compileMacro(previous) else { return XCTFail("Frozen symbol selection accepted scripts") }
        let selected = try MacroCompileRequest(compile: previous.compile, selection: .symbolsAndScriptsV1)
        guard case .compiled(let result) = try compiler.compileMacro(selected) else { return XCTFail("Selected script source failed") }
        let inspection = result.inspection
        XCTAssertEqual(inspection.draft.producer, .compatibilityCompiler(revision: MacroCompilationContract.scriptsCompilerProducer))
        XCTAssertEqual(inspection.trace.generated.map(\.spelling), ["y", "^", "2"])
        let marker = try XCTUnwrap(inspection.trace.generated.first(where: { $0.spelling == "^" }))
        let events = inspection.trace.events.compactMap { event -> (NodeID, UInt32?)? in
            if case .scripts(let node, _, let upper, _) = event { return (node, upper) }
            return nil
        }
        XCTAssertEqual(events.count, 1); XCTAssertEqual(events.first?.1, marker.id)
        let root = try XCTUnwrap(inspection.draft.nodes.first(where: { $0.id == inspection.draft.root }))
        guard case .scripts(_, nil, let upper?, .side) = root.kind else { return XCTFail("Expected real upper script node") }
        XCTAssertEqual(events.first?.0, root.id)
        let upperNode = try XCTUnwrap(inspection.draft.nodes.first(where: { $0.id == upper }))
        guard case .atom(let text, _, _, _) = upperNode.kind else { return XCTFail("Expected script atom") }
        XCTAssertEqual(text, "2")
        XCTAssertThrowsError(try ValidatedNotationDocument(inspection.draft))
        XCTAssertEqual(try JSONDecoder().decode(MacroCompilationInspection.self, from: JSONEncoder().encode(inspection)), inspection)
    }
    func testExplicitMacroScriptErrorsAndRecovery() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        func selected(_ source: String) throws -> MacroCompileRequest {
            try MacroCompileRequest(compile: request(source).compile, selection: .symbolsAndScriptsV1)
        }
        for source in ["x^", "x^2^3", "x_1_2"] {
            guard case .rejected(let diagnostics) = try compiler.compileMacro(selected(source)) else { return XCTFail("Expected syntax rejection: \(source)") }
            XCTAssertTrue(diagnostics.contains { $0.code == .invalidSyntax })
        }
        guard case .compiled(let result) = try compiler.compileMacro(selected("x^{a+b}_2")) else { return XCTFail("Valid request should recover") }
        guard case .scripts(_, let lower?, let upper?, .side) = result.inspection.draft.nodes[Int(result.inspection.draft.root.rawValue)].kind else { return XCTFail("Expected both scripts") }
        XCTAssertNotEqual(lower, upper)
    }

    func testSelectedMacroStructuresUseActualGeneratedCommands() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        for (source, expected) in [("\\def\\f#1{\\frac{#1}{2}}\\f{x}", "\\frac"), ("\\def\\r#1{\\sqrt{#1}}\\r{x}", "\\sqrt")] {
            let prior = try request(source)
            let old = try MacroCompileRequest(compile: prior.compile, selection: .symbolsAndScriptsV1)
            guard case .rejected = try compiler.compileMacro(old) else { return XCTFail("Frozen script selection accepted structure") }
            let selected = try MacroCompileRequest(compile: prior.compile, selection: .structuresV1)
            guard case .compiled(let result) = try compiler.compileMacro(selected) else { return XCTFail("Selected structure source failed: \(source)") }
            let trace = result.inspection.trace
            let token = try XCTUnwrap(trace.generated.first(where: { $0.spelling == expected }))
            let events = trace.events.compactMap { event -> (NodeID, UInt32)? in
                if case .structure(let node, let commandID, _) = event { return (node, commandID) }
                return nil
            }
            XCTAssertEqual(events.count, 1); XCTAssertEqual(events.first?.1, token.id)
            let node = try XCTUnwrap(result.inspection.draft.nodes.first(where: { $0.id == events.first?.0 }))
            if expected == "\\frac" { guard case .fraction = node.kind else { return XCTFail("Expected fraction") } }
            else { guard case .radical(_, nil) = node.kind else { return XCTFail("Expected unindexed radical") } }
            XCTAssertThrowsError(try ValidatedNotationDocument(result.inspection.draft))
        }
    }
    func testSelectedMacroStructureBoundariesAndRecovery() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        func selected(_ source: String) throws -> MacroCompileRequest { try .init(compile: request(source).compile, selection: .structuresV1) }
        for source in ["\\frac{x}", "\\sqrt", "\\sqrt[3]{x}", "\\frac12"] {
            guard case .rejected = try compiler.compileMacro(selected(source)) else { return XCTFail("Unselected or incomplete structure must reject: \(source)") }
        }
        guard case .compiled = try compiler.compileMacro(selected("\\frac{x}{y}")) else { return XCTFail("Fresh structure request must recover") }
    }

    func testNestedMacroStructuresKeepTheirActualCommands() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        let source = "\\def\\f#1{\\frac{#1}{\\sqrt{2}}}\\f{x}"
        let selected = try MacroCompileRequest(compile: request(source).compile, selection: .structuresV1)
        guard case .compiled(let result) = try compiler.compileMacro(selected) else { return XCTFail("Nested macro structures failed") }
        let inspection = result.inspection
        let actual = inspection.trace.events.compactMap { event -> UInt32? in
            if case .structure(_, let command, _) = event { return command }
            return nil
        }
        let tokens = inspection.trace.generated.filter { ["\\frac", "\\sqrt"].contains($0.spelling) }
        XCTAssertEqual(actual.count, 2)
        XCTAssertEqual(Set(actual), Set(tokens.map(\.id)))
        XCTAssertTrue(inspection.draft.nodes.contains { if case .fraction = $0.kind { true } else { false } })
        XCTAssertTrue(inspection.draft.nodes.contains { if case .radical = $0.kind { true } else { false } })
    }

    func testExtendedMacroStructureScansUnbracedBeforeExpansion() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        let old = try request("\\def\\a{xy}\\frac\\a b")
        guard case .rejected = try compiler.compileMacro(MacroCompileRequest(compile: old.compile, selection: .structuresV1)) else { return XCTFail("Frozen braced selection accepted unbraced input") }
        let selected = try MacroCompileRequest(compile: old.compile, selection: .structuresV2)
        guard case .compiled(let result) = try compiler.compileMacro(selected) else { return XCTFail("Unbraced source failed") }
        let draft = result.inspection.draft
        guard case .fraction(let numerator, let denominator, _, _) = draft.nodes[Int(draft.root.rawValue)].kind else { return XCTFail("Expected fraction") }
        let children = draft.nodes[Int(numerator.rawValue)].kind.children
        XCTAssertEqual(children.count, 1)
        let atomTexts = draft.nodes.compactMap { node -> String? in if case .atom(let text, _, _, _) = node.kind { text } else { nil } }
        XCTAssertEqual(atomTexts, ["x", "y", "b"])
        XCTAssertFalse(draft.nodes[Int(denominator.rawValue)].kind.children.isEmpty)
        XCTAssertThrowsError(try ValidatedNotationDocument(draft))
    }
    func testExtendedMacroIndexedRootRetainsActualBrackets() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        let original = try request("\\def\\r#1{\\sqrt[3]{#1}}\\r{x}")
        guard case .rejected = try compiler.compileMacro(MacroCompileRequest(compile: original.compile, selection: .structuresV1)) else { return XCTFail("Frozen selection accepted indexed root") }
        guard case .compiled(let result) = try compiler.compileMacro(MacroCompileRequest(compile: original.compile, selection: .structuresV2)) else { return XCTFail("Indexed root failed") }
        let inspection = result.inspection
        guard case .radical(_, let index?) = inspection.draft.nodes[Int(inspection.draft.root.rawValue)].kind else { return XCTFail("Expected real index") }
        XCTAssertFalse(inspection.draft.nodes[Int(index.rawValue)].origin.spans.isEmpty)
        let opening = try XCTUnwrap(inspection.trace.generated.first(where: { $0.spelling == "[" }))
        let closing = try XCTUnwrap(inspection.trace.generated.first(where: { $0.spelling == "]" }))
        XCTAssertTrue(inspection.trace.events.contains { if case .enterScope(_, _, let id) = $0 { id == opening.id } else { false } })
        XCTAssertTrue(inspection.trace.events.contains { if case .leaveScope(_, let id) = $0 { id == closing.id } else { false } })
        XCTAssertEqual(try JSONDecoder().decode(MacroCompilationInspection.self, from: JSONEncoder().encode(inspection)), inspection)
    }
    func testExtendedMacroStructureFailuresAndRecovery() throws {
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        func selected(_ value: String) throws -> MacroCompileRequest { try .init(compile: request(value).compile, selection: .structuresV2) }
        for input in ["\\frac1", "\\sqrt[3{x}", "\\sqrt[3]"] {
            guard case .rejected = try compiler.compileMacro(selected(input)) else { return XCTFail("Malformed input must reject: \(input)") }
        }
        for input in ["\\frac12", "\\sqrt x", "\\sqrt[{1+2}]{x}"] {
            guard case .compiled = try compiler.compileMacro(selected(input)) else { return XCTFail("Fresh valid input failed: \(input)") }
        }
    }

    func testSelectedPublicMacroCorpusRecordsEveryOutcomeAndRecovery() throws {
        struct CaseList: Decodable { struct Item: Decodable { let id, source, input: String }; let cases: [Item] }
        struct Row: Encodable {
            let id, source, requestedInput, sourceSelection, status: String
            let diagnostics: [Diagnostic]
            let inspection: MacroCompilationInspection?
            let recovery: String
        }
        struct Record: Encodable { let kind, scope: String; let rows: [Row] }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let inputs = try JSONDecoder().decode(CaseList.self, from: Data(contentsOf: root.appendingPathComponent("Specs/RC1/S2/MACRO_CASES.json")))
        XCTAssertEqual(inputs.cases.count, 15)
        XCTAssertEqual(Set(inputs.cases.map(\.id)).count, inputs.cases.count)
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        var rows: [Row] = []
        for (index, item) in inputs.cases.enumerated() {
            let compile = try request(item.source, revision: UInt64(index + 1)).compile
            let selected = try MacroCompileRequest(compile: compile, selection: .structuresV2)
            let outcome = try compiler.compileMacro(selected)
            let status: String, diagnostics: [Diagnostic], inspection: MacroCompilationInspection?, recovery: String
            switch outcome {
            case .compiled(let result):
                status = "compiled"; diagnostics = []; inspection = result.inspection; recovery = "notNeeded"
            case .rejected(let errors):
                status = "rejected"; diagnostics = errors; inspection = nil
                XCTAssertTrue(errors.contains { $0.severity == .error }, item.id)
                let next = try MacroCompileRequest(compile: request("x+1", revision: UInt64(10_000 + index)).compile, selection: .structuresV2)
                if case .compiled = try compiler.compileMacro(next) { recovery = "compiled" } else { recovery = "failed"; XCTFail("Recovery failed after " + item.id) }
            }
            rows.append(.init(id: item.id, source: item.source, requestedInput: item.input,
                              sourceSelection: selected.selection.rawValue, status: status, diagnostics: diagnostics,
                              inspection: inspection, recovery: recovery))
        }
        let record = Record(kind: "RC1.S2.MacroPublicCorpus.v1", scope: "Actual V2 source only; mixed input is attempted as math and is not equivalent to the requested mixed mode; no backend or quality result.", rows: rows)
        if let directory = ProcessInfo.processInfo.environment["RHOE_S2_MACRO_PUBLIC_MATRIX_DIR"] {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(record).write(to: URL(fileURLWithPath: directory).appendingPathComponent("macro-public-v2-corpus.json"))
        }
    }

}
