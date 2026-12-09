import XCTest
import SwiftMathModel
import SwiftMathCatalog
@testable import SwiftMathTeX

final class MacroPilotFrameTests: XCTestCase {
    private func parser(_ text: String, budgets: EngineBudgets = .init()) throws -> CompatibilityParser {
        let source = SourceDocument(key: .init(documentID: "macro-frame-pilot", revision: 1),
                                    text: text, profile: W24Contract.sourceProfile)
        let registry = try RegistrySnapshot.w24EverydaySource()
        let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity,
                                         mode: .inline, budgets: budgets)
        return try CompatibilityParser(request: request, registry: registry,
            lexer: .init(bytes: Array(text.utf8), tokenBudget: budgets.tokens),
            compilerRevision: W24Contract.compilerProducer, fontRecipes: [:])
    }
    private func atomTexts(_ result: MacroPilotInspection) -> [String] {
        result.draft.nodes.compactMap { node in
            if case .atom(let text, _, _, _) = node.kind { return text }
            return nil
        }
    }

    func testFixedAccentPilotBindsGeneratedCommandAndPreservesFrozenDefault() throws {
        let source = #"\def\accent{\hat{x}}\accent"#
        XCTAssertThrowsError(try parser(source).runMacroPilot(scriptsEnabled: true, structuresEnabled: true,
            extendedStructuresEnabled: true, definitionsEnabled: true, bracePilotEnabled: true))
        let result = try parser(source).runMacroPilot(scriptsEnabled: true, structuresEnabled: true,
            extendedStructuresEnabled: true, definitionsEnabled: true, accentPilotEnabled: true)
        let accent = try XCTUnwrap(result.draft.nodes.first { $0.decorationIntent?.kind == .hat })
        XCTAssertEqual(accent.decorationIntent?.nucleus, .character)
        let ids = result.trace.lifecycle.compactMap { event -> UInt32? in
            if case .decoration(let node, let commandID, _) = event, node == accent.id { return commandID }
            return nil
        }
        XCTAssertEqual(ids.count, 1)
        XCTAssertEqual(result.trace.generated.first { $0.id == ids[0] }?.spelling, #"\hat"#)
        XCTAssertEqual(try accent.origin.spans.prefix(2).map(result.draft.sources.primary.slice), [#"\accent"#, #"\hat"#])
        XCTAssertThrowsError(try ValidatedNotationDocument(result.draft))
        XCTAssertThrowsError(try parser(#"\hat{x}"#, budgets: .init(expansionSteps: 0)).runMacroPilot(
            structuresEnabled: true, extendedStructuresEnabled: true, accentPilotEnabled: true))
        XCTAssertTrue(try parser(#"\hat{x}"#).runMacroPilot(structuresEnabled: true,
            extendedStructuresEnabled: true, accentPilotEnabled: true).draft.nodes.contains { $0.decorationIntent?.kind == .hat })
    }

    func testOperatorPilotUsesActualGeneratedCommandAndDefaultScriptPlacement() throws {
        let source = #"\def\op{\sum}\op_{i}^{n}"#
        XCTAssertThrowsError(try parser(source).runMacroPilot(scriptsEnabled: true, definitionsEnabled: true))
        let result = try parser(source).runMacroPilot(scriptsEnabled: true, definitionsEnabled: true,
            operatorPilotEnabled: true)
        let operatorNode = try XCTUnwrap(result.draft.nodes.first { $0.operatorIntent != nil })
        let tokenIDs = result.trace.lifecycle.compactMap { event -> UInt32? in
            if case .directOperator(let node, let tokenID, _) = event, node == operatorNode.id { return tokenID }
            return nil
        }
        XCTAssertEqual(tokenIDs.count, 1)
        XCTAssertEqual(result.trace.generated.first { $0.id == tokenIDs[0] }?.spelling, #"\sum"#)
        XCTAssertEqual(try operatorNode.origin.spans.map(result.draft.sources.primary.slice), [#"\op"#, #"\sum"#])
        XCTAssertTrue(result.draft.nodes.contains { node in
            if case .scripts(let base, let lower?, let upper?, .operatorDefault) = node.kind {
                return base == operatorNode.id && lower != upper
            }
            return false
        })
        XCTAssertThrowsError(try ValidatedNotationDocument(result.draft))
    }

    func testFencePilotKeepsGeneratedDelimitersAndNestedOwners() throws {
        let source = #"\def\f{\left(x\middle|\left[y\right]\right)}\f"#
        XCTAssertThrowsError(try parser(source).runMacroPilot(definitionsEnabled: true))
        let result = try parser(source).runMacroPilot(definitionsEnabled: true, fencePilotEnabled: true)
        let fences = result.draft.nodes.filter { $0.fenceIntent != nil }
        XCTAssertEqual(fences.count, 2)
        let delimiters = result.trace.lifecycle.compactMap { event -> (NodeID, UInt32, UInt32)? in
            if case .delimiter(let node, let command, let argument, _) = event { return (node, command, argument) }
            return nil
        }
        XCTAssertEqual(delimiters.count, 5)
        for (_, command, argument) in delimiters {
            XCTAssertNotNil(result.trace.generated.first { $0.id == command })
            XCTAssertNotNil(result.trace.generated.first { $0.id == argument })
        }
        XCTAssertEqual(result.trace.lifecycle.filter { if case .fence = $0 { true } else { false } }.count, 2)
        XCTAssertThrowsError(try ValidatedNotationDocument(result.draft))
        XCTAssertThrowsError(try parser(#"\left(x"#).runMacroPilot(fencePilotEnabled: true))
        XCTAssertThrowsError(try parser(#"\left({x\right)}"#).runMacroPilot(fencePilotEnabled: true))
        XCTAssertEqual(try parser(#"\left(x\right)"#).runMacroPilot(fencePilotEnabled: true).draft.nodes.filter { $0.fenceIntent != nil }.count, 1)
    }

    func testMatrixPilotUsesGeneratedCellBoundariesAndRejectsRaggedRows() throws {
        let source = #"\def\m{\begin{matrix}a&b\\c&d\end{matrix}}\m"#
        XCTAssertThrowsError(try parser(source).runMacroPilot(extendedStructuresEnabled: true, definitionsEnabled: true))
        let result = try parser(source).runMacroPilot(extendedStructuresEnabled: true, definitionsEnabled: true, matrixPilotEnabled: true)
        let matrix = try XCTUnwrap(result.draft.nodes.first { if case .table = $0.kind { true } else { false } })
        guard case .table(let rows, let intent) = matrix.kind else { return XCTFail("Missing matrix") }
        XCTAssertEqual(rows.map(\.count), [2, 2])
        XCTAssertEqual(intent.environment, .matrix)
        let events = result.trace.lifecycle.filter { if case .matrix = $0 { true } else { false } }
        XCTAssertEqual(events.count, 1)
        if case .matrix(_, let begin, let end, _, _, let separators, _) = events[0] {
            XCTAssertEqual(result.trace.generated.first { $0.id == begin }?.spelling, #"\begin"#)
            XCTAssertEqual(result.trace.generated.first { $0.id == end }?.spelling, #"\end"#)
            XCTAssertEqual(separators.count, 3)
            XCTAssertTrue(separators.allSatisfy { id in result.trace.generated.contains { $0.id == id } })
        }
        XCTAssertThrowsError(try ValidatedNotationDocument(result.draft))
        XCTAssertThrowsError(try parser(#"\begin{matrix}a&b\\c\end{matrix}"#).runMacroPilot(extendedStructuresEnabled: true, matrixPilotEnabled: true))
        XCTAssertThrowsError(try parser(#"\begin{matrix}a&\end{matrix}"#).runMacroPilot(extendedStructuresEnabled: true, matrixPilotEnabled: true))
        XCTAssertNoThrow(try parser(#"\begin{matrix}a\end{matrix}"#).runMacroPilot(extendedStructuresEnabled: true, matrixPilotEnabled: true))
    }

    func testBracePilotUsesActualGeneratedCommandAndArgumentOrigins() throws {
        let machine = try parser(#"\def\b{\overbrace{x}^{n}}\b"#)
        let result = try machine.runMacroPilot(scriptsEnabled: true, structuresEnabled: true,
            extendedStructuresEnabled: true, bracePilotEnabled: true)
        let decoration = try XCTUnwrap(result.draft.nodes.first { $0.decorationIntent?.kind == .overbrace })
        let events = result.trace.lifecycle.compactMap { event -> UInt32? in
            if case .decoration(let node, let commandID, _) = event, node == decoration.id { return commandID }
            return nil
        }
        XCTAssertEqual(events.count, 1)
        let token = try XCTUnwrap(result.trace.generated.first { $0.id == events[0] })
        XCTAssertEqual(token.spelling, #"\overbrace"#)
        XCTAssertEqual(try decoration.origin.spans.prefix(2).map(result.draft.sources.primary.slice), [#"\b"#, #"\overbrace"#])
        XCTAssertTrue(result.draft.nodes.contains { node in
            if case .scripts(let base, nil, let upper?, .limits) = node.kind { return base == decoration.id && upper != base }
            return false
        })
        XCTAssertThrowsError(try ValidatedNotationDocument(result.draft))
    }

    func testBracePilotIsOptInBoundedAndRecoversOnNewRequest() throws {
        XCTAssertThrowsError(try parser(#"\overbrace{x}^{n}"#).runMacroPilot(scriptsEnabled: true, structuresEnabled: true, extendedStructuresEnabled: true))
        XCTAssertThrowsError(try parser(#"\overbrace{x}^{n}_{i}"#).runMacroPilot(scriptsEnabled: true, structuresEnabled: true, extendedStructuresEnabled: true, bracePilotEnabled: true))
        XCTAssertThrowsError(try parser(#"\overbrace{x}"#, budgets: .init(expansionSteps: 0)).runMacroPilot(scriptsEnabled: true, structuresEnabled: true, extendedStructuresEnabled: true, bracePilotEnabled: true))
        let recovered = try parser(#"\underbrace{x}_{n}"#).runMacroPilot(scriptsEnabled: true, structuresEnabled: true, extendedStructuresEnabled: true, bracePilotEnabled: true)
        XCTAssertTrue(recovered.draft.nodes.contains { node in
            if case .scripts(_, let lower?, nil, .limits) = node.kind { return lower.rawValue < node.id.rawValue }
            return false
        })
    }

    func testCenteredDotsAndBraceUseOneOwnedCursorWithActualOrigins() throws {
        let source = #"\underbrace{x_1+\cdots+x_n}_{S}"#
        let machine = try parser(source)
        let result = try machine.runMacroPilot(scriptsEnabled: true, structuresEnabled: true,
            extendedStructuresEnabled: true, bracePilotEnabled: true, centeredDotsPilotEnabled: true)
        let dots = try XCTUnwrap(result.draft.nodes.first { node in
            if case .atom(let text, _, _, _) = node.kind { return text == "⋯" }
            return false
        })
        XCTAssertEqual(try dots.origin.spans.map(result.draft.sources.primary.slice), [#"\cdots"#])
        let bindings = result.trace.lifecycle.compactMap { event -> (UInt32, UInt32?)? in
            if case .centeredDots(let node, let invocation, let future, _) = event, node == dots.id { return (invocation, future) }
            return nil
        }
        XCTAssertEqual(bindings.count, 1)
        XCTAssertEqual(result.trace.originals.first { $0.id == bindings[0].0 }?.spelling, #"\cdots"#)
        XCTAssertEqual(result.trace.originals.first { $0.id == bindings[0].1 }?.spelling, "+")
        XCTAssertTrue(result.draft.nodes.contains { node in
            if case .scripts(_, let lower?, nil, .limits) = node.kind { return lower.rawValue < node.id.rawValue }
            return false
        })
        XCTAssertThrowsError(try ValidatedNotationDocument(result.draft))
    }

    func testCenteredDotsPilotRejectsUnimplementedTrailingSpace() throws {
        XCTAssertThrowsError(try parser(#"\cdots,"#).runMacroPilot(centeredDotsPilotEnabled: true))
        let recovery = try parser(#"\cdots+x"#).runMacroPilot(centeredDotsPilotEnabled: true)
        XCTAssertEqual(atomTexts(recovery), ["⋯", "+", "x"])
        XCTAssertThrowsError(try parser(#"\cdots+x"#).runMacroPilot())
    }

    func testAuthoredTextBraceAndDotsShareOneCursorWithoutInventedSpans() throws {
        let source = #"\overbrace{a+\cdots+a}^{n\text{ terms}}"#
        let result = try parser(source).runMacroPilot(scriptsEnabled: true, structuresEnabled: true,
            extendedStructuresEnabled: true, bracePilotEnabled: true, centeredDotsPilotEnabled: true, authoredTextPilotEnabled: true)
        let text = result.draft.nodes.compactMap { node -> (SourceSpan, String)? in
            if case .leaf(_, let span, let logical) = node.textIntent { return (span, logical) }
            return nil
        }
        XCTAssertEqual(text.map { $0.1 }.joined(), "\u{00a0}terms")
        XCTAssertEqual(try text.map { try result.draft.sources.primary.slice($0.0) }.joined(), " terms")
        XCTAssertEqual(result.trace.lifecycle.filter { if case .textLeaf = $0 { true } else { false } }.count, 6)
        XCTAssertEqual(result.trace.lifecycle.filter { if case .textScope = $0 { true } else { false } }.count, 1)
        XCTAssertTrue(result.trace.lifecycle.contains { if case .centeredDots = $0 { true } else { false } })
        XCTAssertThrowsError(try ValidatedNotationDocument(result.draft))
    }

    func testAuthoredTextPilotRefusesGeneratedTextAndOldRouteStaysFrozen() throws {
        XCTAssertThrowsError(try parser(#"\text{x}"#).runMacroPilot())
        XCTAssertThrowsError(try parser(#"\def\t{\text{x}}\t"#).runMacroPilot(scriptsEnabled: true, structuresEnabled: true,
            extendedStructuresEnabled: true, authoredTextPilotEnabled: true))
        let recovery = try parser(#"\text{x}"#).runMacroPilot(scriptsEnabled: true, structuresEnabled: true,
            extendedStructuresEnabled: true, authoredTextPilotEnabled: true)
        XCTAssertEqual(recovery.draft.nodes.filter { $0.textIntent != nil }.count, 2)
    }

    func testExistingParseMachineConsumesGeneratedSymbolsAndRealOrigins() throws {
        let source = "\\def\\f#1{#1+#1}\\f{x}"
        let machine = try parser(source)
        let result = try machine.runMacroPilot()
        XCTAssertEqual(atomTexts(result), ["x", "+", "x"])
        XCTAssertEqual(result.draft.producer, .compatibilityCompiler(revision: "S2.B.macro.internal-pilot.v1"))
        XCTAssertEqual(result.draft.sources.primary.text, source)
        XCTAssertEqual(result.trace.definitions.count, 1)
        XCTAssertEqual(result.trace.events.count, 1)
        XCTAssertEqual(result.trace.generated.map(\.spelling), ["x", "+", "x"])
        XCTAssertEqual(result.symbolBindings.map(\.tokenID), result.trace.generated.map(\.id))
        XCTAssertEqual(Set(result.symbolBindings.map(\.node)).count, 3)
        XCTAssertThrowsError(try ValidatedNotationDocument(result.draft)) // inspection is not backend authority
        let first = result.draft.nodes.first!
        XCTAssertEqual(try first.origin.spans.map(result.draft.sources.primary.slice), ["\\f", "#", "1", "x"])
        XCTAssertTrue(first.origin.expansions.isEmpty) // internal contributor inspection, not authenticated expansion
        guard case .row(let children) = result.draft.nodes[Int(result.draft.root.rawValue)].kind else {
            return XCTFail("Expected the existing parse machine's row")
        }
        XCTAssertEqual(children.count, 3)
        XCTAssertThrowsError(try machine.run()) // never publish as a legacy compiler result
        XCTAssertThrowsError(try machine.runMacroPilot())
    }

    func testDefinitionsRunAtTheirActualPosition() throws {
        let machine = try parser("\\def\\f{x}\\f\\def\\f{y}\\f")
        let result = try machine.runMacroPilot()
        XCTAssertEqual(atomTexts(result), ["x", "y"])
        XCTAssertEqual(result.trace.definitions.count, 2)
        XCTAssertEqual(result.trace.events.count, 2)
    }

    func testNestedMacroExpansionUsesTheSameFrames() throws {
        let machine = try parser("\\def\\g#1{#1+#1}\\def\\f{\\g}\\f{x}")
        let result = try machine.runMacroPilot()
        XCTAssertEqual(atomTexts(result), ["x", "+", "x"])
        XCTAssertEqual(result.trace.definitions.count, 2)
        XCTAssertEqual(result.trace.events.count, 2)
        XCTAssertEqual(result.trace.generated.map(\.spelling), ["\\g", "x", "+", "x"])
    }

    func testLocalAndGlobalDefinitionsUseRealGroupScope() throws {
        let local = try parser("\\def\\f{x}{\\def\\f{y}\\f}\\f").runMacroPilot()
        XCTAssertEqual(atomTexts(local), ["y", "x"])
        let groups = local.draft.nodes.filter { if case .group = $0.kind { true } else { false } }
        XCTAssertEqual(groups.count, 1)
        let group = try XCTUnwrap(groups.first)
        XCTAssertEqual(try local.draft.sources.primary.slice(try XCTUnwrap(group.origin.spans.first)), "{")
        XCTAssertEqual(try local.draft.sources.primary.slice(try XCTUnwrap(group.origin.spans.last)), "}")
        let global = try parser("{\\gdef\\f{x}}\\f").runMacroPilot()
        XCTAssertEqual(atomTexts(global), ["x"])
        XCTAssertTrue(global.draft.nodes.contains { if case .group = $0.kind { true } else { false } })
    }

    func testScopeTraceRecordsActualBraceAndExecutionOrder() throws {
        let result = try parser("\\def\\f{x}{\\def\\f{y}\\f}\\f").runMacroPilot()
        let events = result.trace.lifecycle
        XCTAssertEqual(events.count, 8)
        guard case .definition(let outer, let outerPrimitive, nil, false) = events[0],
              case .enterScope(let scope, nil, let opening?) = events[1],
              case .definition(let inner, let innerPrimitive, let innerScope?, false) = events[2],
              case .expansion(let firstEvent, let innerCall, let expansionScope?) = events[3],
              case .symbol(let innerNode, let innerToken, let symbolScope?) = events[4],
              case .leaveScope(let closed, let closing?) = events[5],
              case .expansion(let secondEvent, let outerCall, nil) = events[6],
              case .symbol(let outerNode, let outerToken, nil) = events[7] else {
            return XCTFail("Unexpected actual macro lifecycle")
        }
        XCTAssertEqual([outer, inner], [0, 1])
        XCTAssertEqual(scope, innerScope); XCTAssertEqual(scope, expansionScope); XCTAssertEqual(scope, symbolScope); XCTAssertEqual(scope, closed)
        XCTAssertEqual(result.symbolBindings.map(\.node), [innerNode, outerNode])
        XCTAssertEqual(result.symbolBindings.map(\.tokenID), [innerToken, outerToken])
        XCTAssertEqual([firstEvent, secondEvent], [0, 1])
        XCTAssertEqual(result.trace.definitions[Int(outer)].primitiveTokenID, outerPrimitive)
        XCTAssertEqual(result.trace.definitions[Int(inner)].primitiveTokenID, innerPrimitive)
        XCTAssertEqual(result.trace.events[firstEvent].invocationID, innerCall)
        XCTAssertEqual(result.trace.events[secondEvent].invocationID, outerCall)
        let originals = result.trace.originals
        let source = result.draft.sources.primary
        XCTAssertEqual(try source.slice(try XCTUnwrap(originals.first(where: { $0.id == opening })).span), "{")
        XCTAssertEqual(try source.slice(try XCTUnwrap(originals.first(where: { $0.id == closing })).span), "}")
    }

    func testLifecycleRejectsReorderedAndWrongScopeEvents() throws {
        let source = "\\def\\f{x}{\\def\\f{y}\\f}\\f"
        let firstParser = try parser(source)
        let first = try firstParser.runMacroPilot()
        let firstCursor = try XCTUnwrap(firstParser.activeMacroCursor)
        var reordered = first.trace.lifecycle
        reordered.swapAt(1, 2)
        XCTAssertThrowsError(try firstParser.validateMacroLifecycle(reordered, trace: first.trace, input: firstCursor))

        let secondParser = try parser(source)
        let second = try secondParser.runMacroPilot()
        let secondCursor = try XCTUnwrap(secondParser.activeMacroCursor)
        var wrongScope = second.trace.lifecycle
        guard case .symbol(let node, let tokenID, _) = wrongScope[4] else { return XCTFail("Missing scoped symbol") }
        wrongScope[4] = .symbol(node: node, tokenID: tokenID, scope: nil)
        XCTAssertThrowsError(try secondParser.validateMacroLifecycle(wrongScope, trace: second.trace, input: secondCursor))
    }

    func testLifecycleRejectsSubstitutedRealBraceToken() throws {
        let machine = try parser("\\def\\f{x}{\\def\\f{y}\\f}\\f")
        let result = try machine.runMacroPilot()
        let cursor = try XCTUnwrap(machine.activeMacroCursor)
        var events = result.trace.lifecycle
        guard case .enterScope(let id, let parent, let actual?) = events[1] else {
            return XCTFail("Missing actual group opening")
        }
        let other = try XCTUnwrap(result.trace.originals.first {
            $0.id != actual && $0.spelling.utf8.elementsEqual("{".utf8)
        })
        events[1] = .enterScope(id: id, parent: parent, openingTokenID: other.id)
        XCTAssertThrowsError(try machine.validateMacroLifecycle(events, trace: result.trace, input: cursor))
        XCTAssertThrowsError(try cursor.completedTrace()) // an authentication failure is terminal
        XCTAssertThrowsError(try cursor.verifyCompletedTrace(result.trace))
        XCTAssertEqual(atomTexts(try parser("x").runMacroPilot()), ["x"]) // a new request recovers
    }

    func testIdenticalForeignRequestTraceCannotBeReused() throws {
        let firstParser = try parser("\\def\\f{x}\\f")
        let secondParser = try parser("\\def\\f{x}\\f")
        let first = try firstParser.runMacroPilot(), second = try secondParser.runMacroPilot()
        XCTAssertEqual(first.trace.originals.map(\.spelling), second.trace.originals.map(\.spelling))
        XCTAssertEqual(first.trace.generated.map(\.spelling), second.trace.generated.map(\.spelling))
        XCTAssertNotEqual(first.trace, second.trace)
        let cursor = try XCTUnwrap(firstParser.activeMacroCursor)
        XCTAssertNoThrow(try cursor.verifyCompletedTrace(first.trace))
        XCTAssertThrowsError(try cursor.verifyCompletedTrace(second.trace))
        XCTAssertThrowsError(try cursor.verifyCompletedTrace(first.trace)) // failure is terminal
    }

    func testGlobalDefinitionTraceKeepsItsActualScopeAndLifetime() throws {
        let result = try parser("{\\gdef\\f{x}}\\f").runMacroPilot()
        let events = result.trace.lifecycle
        XCTAssertEqual(events.count, 5)
        guard case .enterScope(let id, nil, let opening?) = events[0],
              case .definition(let definition, _, let definitionScope?, true) = events[1],
              case .leaveScope(let closingScope, let closing?) = events[2],
              case .expansion(let index, _, nil) = events[3],
              case .symbol(let node, let tokenID, nil) = events[4] else {
            return XCTFail("Unexpected global-definition lifecycle")
        }
        XCTAssertEqual(id, definitionScope); XCTAssertEqual(id, closingScope)
        XCTAssertEqual(definition, 0); XCTAssertEqual(index, 0)
        XCTAssertEqual(result.symbolBindings.first?.node, node)
        XCTAssertEqual(result.symbolBindings.first?.tokenID, tokenID)
        XCTAssertNotEqual(opening, closing)
        XCTAssertEqual(atomTexts(result), ["x"])
    }

    func testGeneratedGroupBracesKeepActualScopeTokenIdentity() throws {
        let result = try parser("\\def\\f{{x}}\\f").runMacroPilot()
        XCTAssertEqual(atomTexts(result), ["x"])
        let entries = result.trace.lifecycle.compactMap { event -> UInt32? in
            if case .enterScope(_, _, let opening) = event { return opening }
            return nil
        }
        let exits = result.trace.lifecycle.compactMap { event -> UInt32? in
            if case .leaveScope(_, let closing) = event { return closing }
            return nil
        }
        XCTAssertEqual(entries.count, 1); XCTAssertEqual(exits.count, 1)
        let opening = try XCTUnwrap(result.trace.generated.first(where: { $0.id == entries[0] }))
        let closing = try XCTUnwrap(result.trace.generated.first(where: { $0.id == exits[0] }))
        XCTAssertEqual(opening.spelling, "{"); XCTAssertEqual(closing.spelling, "}")
        XCTAssertNotEqual(opening.id, closing.id)
    }

    func testEmptyGroupsRetainActualBracesAndUnclosedGroupsReject() throws {
        let result = try parser("{{}}x").runMacroPilot()
        XCTAssertEqual(atomTexts(result), ["x"])
        let groups = result.draft.nodes.filter { if case .group = $0.kind { true } else { false } }
        XCTAssertEqual(groups.count, 2)
        for group in groups {
            XCTAssertEqual(try result.draft.sources.primary.slice(try XCTUnwrap(group.origin.spans.first)), "{")
            XCTAssertEqual(try result.draft.sources.primary.slice(try XCTUnwrap(group.origin.spans.last)), "}")
        }
        XCTAssertThrowsError(try parser("{x").runMacroPilot())
        XCTAssertEqual(atomTexts(try parser("x").runMacroPilot()), ["x"])
    }

    func testUnmigratedSyntaxRejectsAndAnotherRequestRecovers() throws {
        let machine = try parser("\\def\\f#1{#1^2}\\f{x}")
        XCTAssertThrowsError(try machine.runMacroPilot()) { error in
            XCTAssertEqual((error as? TeXFailure)?.code, .unsupportedFeature)
        }
        XCTAssertThrowsError(try machine.run())
        XCTAssertEqual(atomTexts(try parser("x+1").runMacroPilot()), ["x", "+", "1"])
        XCTAssertThrowsError(try parser("\\frac{x}{y}").runMacroPilot()) { error in
            XCTAssertEqual((error as? TeXFailure)?.code, .unsupportedFeature)
        }
    }

    func testRecursiveExpansionStopsAtExistingBudgetAndFreshRequestRecovers() throws {
        let machine = try parser("\\def\\f{\\f}\\f", budgets: .init(expansionSteps: 3))
        XCTAssertThrowsError(try machine.runMacroPilot())
        XCTAssertThrowsError(try machine.run())
        XCTAssertEqual(atomTexts(try parser("x").runMacroPilot()), ["x"])
    }
}
