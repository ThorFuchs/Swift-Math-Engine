import XCTest
import SwiftMathModel
import SwiftMathCatalog
@testable import SwiftMathTeX

final class TextMacroFrontendStateTests: XCTestCase {
    func testProductionParserAndMacroStateShareTheExactAuthoredTape() throws {
        let source = SourceDocument(key: .init(documentID: "shared-tape", revision: 7),
            text: "\\def\\f#1{#1+#1}\\f{x}", profile: W24Contract.sourceProfile)
        let registry = try RegistrySnapshot.w24EverydaySource()
        let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .inline)
        let parser = try CompatibilityParser(request: request, registry: registry,
            lexer: .init(bytes: Array(source.text.utf8), tokenBudget: request.budgets.tokens),
            compilerRevision: W24Contract.compilerProducer, fontRecipes: [:])
        let shared = try parser.makeMacroState()
        let separatelyScanned = try TextMacroFrontendState(source: source, budgets: request.budgets)
        XCTAssertEqual(shared.references.map(\.id), separatelyScanned.references.map(\.id))
        XCTAssertTrue(zip(shared.references, separatelyScanned.references).allSatisfy {
            $0.spelling.utf8.elementsEqual($1.spelling.utf8)
        })
        XCTAssertNotEqual(shared.references, separatelyScanned.references)
        XCTAssertEqual(shared.originalTokens.map(\.range), parser.tokens.map(\.range))
        XCTAssertEqual(shared.originalTokens.map(\.spellingRange), parser.tokens.map(\.spellingRange))
        XCTAssertEqual(shared.work.tokens, separatelyScanned.work.tokens)
        XCTAssertEqual(parser.cursor, 0) // constructing the state never advances the parser
        var stream = TextMacroTokenStream()
        try shared.push(shared.references, onto: &stream)
        let primitive = try XCTUnwrap(shared.pop(from: &stream))
        try shared.define(command: primitive, input: &stream)
        let first = try XCTUnwrap(shared.expandedHead(in: &stream))
        XCTAssertEqual(first.spelling, "x")
        XCTAssertEqual(try shared.authoredContributions(for: first.id).map(source.slice), ["\\f", "#", "1", "x"])
        guard case .generated(let id, let eventIndex, _, let spans) = try shared.parserLocation(for: first) else {
            return XCTFail("Generated token was misclassified as authored")
        }
        XCTAssertEqual(id, first.id); XCTAssertEqual(eventIndex, 0)
        XCTAssertEqual(try spans.map(source.slice), ["\\f", "#", "1", "x"])
        guard case .authored(let span) = try shared.parserLocation(for: primitive) else {
            return XCTFail("Original token was misclassified as generated")
        }
        XCTAssertEqual(try source.slice(span), "\\def")
        XCTAssertThrowsError(try shared.parserLocation(for: .init(id: first.id, spelling: "forged")))
        XCTAssertThrowsError(try shared.sourceSpan(for: first.id)) // generated IDs never acquire invented byte ranges
    }

    func testSharedTapeRejectsChangedSourceIdentityBytesAndRawMode() throws {
        let source = SourceDocument(key: .init(documentID: "tape", revision: 1),
                                    text: "é", profile: W24Contract.sourceProfile)
        let lexer = TeXLexer(bytes: Array(source.text.utf8), tokenBudget: 100)
        let tape = try TeXParserTokenTape.scan(source: source, lexer: lexer, mode: .ordinary, maximumDepth: 128)
        let wrongRevision = SourceDocument(key: .init(documentID: "tape", revision: 2), text: source.text, profile: source.profile)
        let wrongBytes = SourceDocument(key: source.key, text: "e\u{301}", profile: source.profile)
        XCTAssertThrowsError(try TextMacroFrontendState(source: wrongRevision, budgets: .init(), parserTape: tape))
        XCTAssertThrowsError(try TextMacroFrontendState(source: wrongBytes, budgets: .init(), parserTape: tape))
        let rawTape = try TeXParserTokenTape.scan(source: source, lexer: lexer, mode: .rawDataLiteral, maximumDepth: 128)
        XCTAssertThrowsError(try TextMacroFrontendState(source: source, budgets: .init(), parserTape: rawTape))
        let wrongLexer = TeXLexer(bytes: Array("x".utf8), tokenBudget: 100)
        XCTAssertThrowsError(try TeXParserTokenTape.scan(source: source, lexer: wrongLexer, mode: .ordinary, maximumDepth: 128))
        let canonicalID = SourceDocument(key: .init(documentID: "é", revision: 1), text: "x", profile: source.profile)
        let otherID = SourceDocument(key: .init(documentID: "e\u{301}", revision: 1), text: "x", profile: source.profile)
        let idTape = try TeXParserTokenTape.scan(source: canonicalID,
            lexer: .init(bytes: Array("x".utf8), tokenBudget: 100), mode: .ordinary, maximumDepth: 128)
        XCTAssertThrowsError(try TextMacroFrontendState(source: otherID, budgets: .init(), parserTape: idTape))
    }

    func testSharedTapeChargesTheSameLexicalWorkBeforeReferences() throws {
        let source = SourceDocument(key: .init(documentID: "budget-tape", revision: 1),
                                    text: "x+y", profile: W24Contract.sourceProfile)
        let lexer = TeXLexer(bytes: Array(source.text.utf8), tokenBudget: 100)
        let tape = try TeXParserTokenTape.scan(source: source, lexer: lexer, mode: .ordinary, maximumDepth: 128)
        let limits = EngineBudgets(tokens: 2)
        XCTAssertThrowsError(try TextMacroFrontendState(source: source, budgets: limits, parserTape: tape)) { error in
            XCTAssertEqual((error as? TeXFailure)?.code, .resourceExhausted)
            XCTAssertEqual((error as? TeXFailure)?.range, 2..<3)
        }
        XCTAssertThrowsError(try TextMacroFrontendState(source: source, budgets: limits)) { error in
            XCTAssertEqual((error as? TeXFailure)?.code, .resourceExhausted)
            XCTAssertEqual((error as? TeXFailure)?.range, 2..<3)
        }
        let shared = try TextMacroFrontendState(source: source, budgets: .init(), parserTape: tape)
        let independent = try TextMacroFrontendState(source: source, budgets: .init())
        XCTAssertEqual(shared.work.tokens, independent.work.tokens)
        XCTAssertEqual(shared.references.map(\.id), independent.references.map(\.id))
        XCTAssertEqual(shared.references.map(\.spelling), independent.references.map(\.spelling))
        XCTAssertNotEqual(shared.references, independent.references)
    }

    func testRequestLocalMacroArenaRejectsCrossRequestTokenReplay() throws {
        let source = SourceDocument(key: .init(documentID: "arena-replay", revision: 1),
                                    text: "\\def\\f{x}\\f", profile: W24Contract.sourceProfile)
        let first = try TextMacroFrontendState(source: source, budgets: .init())
        let second = try TextMacroFrontendState(source: source, budgets: .init())
        let foreign = try XCTUnwrap(second.references.first)
        XCTAssertEqual(foreign.id, first.references[0].id)
        XCTAssertEqual(foreign.spelling, first.references[0].spelling)
        XCTAssertNotEqual(foreign, first.references[0])
        XCTAssertThrowsError(try first.parserLocation(for: foreign))
        var stream = TextMacroTokenStream()
        XCTAssertThrowsError(try first.push([foreign], onto: &stream))
        XCTAssertTrue(stream.isEmpty)
        try first.push(first.references, onto: &stream)
        let primitive = try XCTUnwrap(first.pop(from: &stream))
        try first.define(command: primitive, input: &stream)
        let generated = try XCTUnwrap(first.expandedHead(in: &stream))
        guard case .generated = try first.parserLocation(for: generated) else {
            return XCTFail("Expected request-owned generated location")
        }
        var otherStream = TextMacroTokenStream()
        try second.push(second.references, onto: &otherStream)
        let otherPrimitive = try XCTUnwrap(second.pop(from: &otherStream))
        try second.define(command: otherPrimitive, input: &otherStream)
        let otherGenerated = try XCTUnwrap(second.expandedHead(in: &otherStream))
        XCTAssertEqual(generated.id, otherGenerated.id)
        XCTAssertEqual(generated.spelling, otherGenerated.spelling)
        XCTAssertNotEqual(generated, otherGenerated)
        XCTAssertThrowsError(try second.parserLocation(for: generated))
        XCTAssertThrowsError(try first.parserLocation(for: otherGenerated))
    }

    func testCreatingMacroStateDoesNotChangeRealParserOutput() throws {
        let source = SourceDocument(key: .init(documentID: "shared-parser-control", revision: 1),
                                    text: "x+y", profile: W24Contract.sourceProfile)
        let registry = try RegistrySnapshot.w24EverydaySource()
        let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .inline)
        let parser = try CompatibilityParser(request: request, registry: registry,
            lexer: .init(bytes: Array(source.text.utf8), tokenBudget: request.budgets.tokens),
            compilerRevision: W24Contract.compilerProducer, fontRecipes: [:])
        _ = try parser.makeMacroState()
        let actual = try parser.run()
        guard case .compiled(let expected) = try TeXCompiler(registry: registry).compile(request) else {
            return XCTFail("Production control did not compile")
        }
        XCTAssertEqual(try InspectionEncoding.encode(actual), try InspectionEncoding.encode(expected))
    }
    func testActualExpansionTraceRetainsDefinitionAndGeneratedLinks() throws {
        let source = SourceDocument(key: .init(documentID: "trace", revision: 1),
            text: "\\def\\f#1{#1+#1}\\f{x}", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        var cursor = 0
        try state.define(cursor: &cursor)
        let output = try state.expandKnownStream(Array(state.references[cursor...]))
        let before = state.work.tokens
        let trace = try state.tokenTrace()
        XCTAssertEqual(trace.definitions.count, 1)
        XCTAssertEqual(try source.slice(trace.originals[Int(trace.definitions[0].primitiveTokenID)].span), "\\def")
        XCTAssertEqual(try source.slice(trace.originals[Int(trace.definitions[0].scanned.nameID)].span), "\\f")
        XCTAssertEqual(trace.events.count, 1)
        XCTAssertEqual(trace.generated.map(\.id), output.map(\.id))
        XCTAssertEqual(trace.generated.map(\.spelling), ["x", "+", "x"])
        XCTAssertTrue(trace.generated.allSatisfy { $0.eventIndex == 0 })
        XCTAssertEqual(state.work.tokens - before,
                       trace.originals.count + 2 * trace.generated.count + trace.definitions.count + trace.events.count + trace.lifecycle.count)
    }

    func testParserHeadExpansionDoesNotRunLaterDefinitionsEarly() throws {
        let source = SourceDocument(key: .init(documentID: "parser-head", revision: 1),
            text: "\\def\\f{x}\\f\\def\\f{y}\\f", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        var stream = TextMacroTokenStream()
        try state.push(state.references, onto: &stream)
        let firstPrimitive = try XCTUnwrap(state.expandedHead(in: &stream))
        XCTAssertEqual(firstPrimitive.spelling, "\\def")
        XCTAssertEqual(try state.pop(from: &stream), firstPrimitive)
        try state.define(command: firstPrimitive, input: &stream)
        let first = try XCTUnwrap(state.expandedHead(in: &stream))
        XCTAssertEqual(first.spelling, "x")
        XCTAssertEqual(try state.expandedHead(in: &stream), first)
        XCTAssertEqual(state.expansionEvents.count, 1)
        XCTAssertEqual(try state.pop(from: &stream), first)
        let secondPrimitive = try XCTUnwrap(state.expandedHead(in: &stream))
        XCTAssertEqual(secondPrimitive.spelling, "\\def")
        XCTAssertEqual(try state.pop(from: &stream), secondPrimitive)
        try state.define(command: secondPrimitive, input: &stream)
        XCTAssertEqual(try state.expandedHead(in: &stream)?.spelling, "y")
        XCTAssertEqual(state.expansionEvents.count, 2)
    }

    func testParserHeadRespectsActualParserScopeTransitions() throws {
        let source = SourceDocument(key: .init(documentID: "parser-scope", revision: 1),
            text: "\\def\\f{x}{\\def\\f{y}\\f}\\f", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        var stream = TextMacroTokenStream()
        try state.push(state.references, onto: &stream)
        let outer = try XCTUnwrap(state.pop(from: &stream))
        try state.define(command: outer, input: &stream)
        XCTAssertEqual(try state.pop(from: &stream)?.spelling, "{")
        try state.enterScope()
        let inner = try XCTUnwrap(state.pop(from: &stream))
        try state.define(command: inner, input: &stream)
        XCTAssertEqual(try state.expandedHead(in: &stream)?.spelling, "y")
        _ = try state.pop(from: &stream)
        XCTAssertEqual(try state.pop(from: &stream)?.spelling, "}")
        try state.leaveScope()
        XCTAssertEqual(try state.expandedHead(in: &stream)?.spelling, "x")
    }

    func testNestedGeneratedContributionWalkKeepsActualAuthoredSpans() throws {
        let source = SourceDocument(key: .init(documentID: "nested-contributors", revision: 7),
            text: "\\def\\g#1{#1+#1}\\def\\f{\\g}\\f{x}", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        var cursor = 0
        try state.define(cursor: &cursor)
        try state.define(cursor: &cursor)
        let result = try state.expandKnownStream(Array(state.references[cursor...]))
        XCTAssertEqual(result.map(\.spelling), ["x", "+", "x"])
        let first = try state.authoredContributions(for: result[0].id)
        XCTAssertEqual(try first.map(source.slice), ["\\f", "\\g", "#", "1", "x"])
        XCTAssertTrue(first.allSatisfy { $0.source == source.key })
        XCTAssertThrowsError(try state.authoredContributions(for: UInt32.max))
        XCTAssertThrowsError(try state.sourceSpan(for: result[0].id))
    }

    func testActualLexerDefinitionInvocationAndSourceProvenance() throws {
        let source = SourceDocument(key: .init(documentID: "macro-input", revision: 4),
            text: "\\def\\f#1{#1+#1}\\f{x}", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        var cursor = 0
        try state.define(cursor: &cursor)
        let expansion = try state.expand(cursor: &cursor)
        XCTAssertEqual(expansion.output.map(\.spelling), ["x", "+", "x"])
        guard case .argument(let first, let marker, _, _) = expansion.output[0].origin,
              case .argument(let second, _, _, _) = expansion.output[2].origin else {
            return XCTFail("Missing argument provenance")
        }
        XCTAssertEqual(first, second)
        XCTAssertEqual(try source.slice(state.sourceSpan(for: first)), "x")
        XCTAssertEqual(try source.slice(state.sourceSpan(for: marker)), "#")
        XCTAssertEqual(try source.slice(state.sourceSpan(for: expansion.invocationID)), "\\f")
        XCTAssertEqual(cursor, state.references.count)
    }

    func testNestedExpansionUsesEarlierGeneratedTokenWithoutInventedSpan() throws {
        let source = SourceDocument(key: .init(documentID: "nested", revision: 2),
            text: "\\def\\g{x}\\def\\f{\\g}\\f", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        var cursor = 0
        try state.define(cursor: &cursor)
        try state.define(cursor: &cursor)
        let invocation = state.references[cursor]
        cursor += 1
        let first = try state.expand(invocation: invocation, input: state.references, cursor: &cursor)
        XCTAssertEqual(first.tokens.map(\.spelling), ["\\g"])
        var emptyCursor = 0
        let second = try state.expand(invocation: first.tokens[0], input: [], cursor: &emptyCursor)
        XCTAssertEqual(second.tokens.map(\.spelling), ["x"])
        XCTAssertEqual(second.event.invocationID, first.tokens[0].id)
        XCTAssertNotNil(state.generatedOrigins[first.tokens[0].id])
        XCTAssertEqual(state.generatedEventIndices[first.tokens[0].id], 0)
        XCTAssertEqual(state.generatedEventIndices[second.tokens[0].id], 1)
        XCTAssertThrowsError(try state.sourceSpan(for: first.tokens[0].id))
        XCTAssertEqual(state.work.expansionSteps, 2)
    }

    func testIterativeNestedStreamUsesOriginalSourceAndGeneratedAncestry() throws {
        let source = SourceDocument(key: .init(documentID: "stream", revision: 1),
            text: "\\def\\g{x}\\def\\f{\\g}\\f", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        var cursor = 0
        try state.define(cursor: &cursor)
        try state.define(cursor: &cursor)
        let output = try state.expandZeroArgumentStream(invocation: state.references[cursor])
        XCTAssertEqual(output.map(\.spelling), ["x"])
        XCTAssertEqual(state.expansionEvents.count, 2)
        XCTAssertEqual(state.generatedEventIndices[output[0].id], 1)
        XCTAssertEqual(state.work.liveDepth, 0)
    }

    func testIterativeRecursiveStreamFailsAtBudgetAndNewRequestRecovers() throws {
        let source = SourceDocument(key: .init(documentID: "stream-loop", revision: 1),
            text: "\\def\\f{\\f}\\f", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init(expansionSteps: 3))
        var cursor = 0
        try state.define(cursor: &cursor)
        XCTAssertThrowsError(try state.expandZeroArgumentStream(invocation: state.references[cursor])) { error in
            XCTAssertEqual((error as? TextMacroWorkBudget.Failure)?.dimension, .expansionSteps)
        }
        XCTAssertEqual(state.work.expansionSteps, 3)
        let healthySource = SourceDocument(key: .init(documentID: "healthy", revision: 1),
            text: "\\def\\f{x}\\f", profile: W24Contract.sourceProfile)
        let healthy = try TextMacroFrontendState(source: healthySource, budgets: .init())
        var healthyCursor = 0
        try healthy.define(cursor: &healthyCursor)
        XCTAssertEqual(try healthy.expandZeroArgumentStream(invocation: healthy.references[healthyCursor]).map(\.spelling), ["x"])
    }

    func testDefinitionAndInvocationConsumeTheSameActualTokenStream() throws {
        let source = SourceDocument(key: .init(documentID: "one-stream", revision: 1),
            text: "\\def\\f#1{#1+#1}\\f{x}", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        var stream = TextMacroTokenStream()
        try state.push(state.references, onto: &stream)
        let primitive = try XCTUnwrap(state.pop(from: &stream))
        try state.define(command: primitive, input: &stream)
        let invocation = try XCTUnwrap(state.pop(from: &stream))
        let result = try state.expand(invocation: invocation, input: &stream)
        XCTAssertEqual(result.tokens.map(\.spelling), ["x", "+", "x"])
        XCTAssertTrue(stream.isEmpty)
        XCTAssertEqual(result.event.invocationID, invocation.id)
        XCTAssertEqual(try source.slice(state.sourceSpan(for: primitive.id)), "\\def")
    }

    func testParameterizedNestedExpansionConsumesArgumentAcrossChunks() throws {
        let source = SourceDocument(key: .init(documentID: "chunk-argument", revision: 1),
            text: "\\def\\g#1{#1+#1}\\def\\f{\\g}\\f{x}", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        var cursor = 0
        try state.define(cursor: &cursor)
        try state.define(cursor: &cursor)
        let output = try state.expandKnownStream(Array(state.references[cursor...]))
        XCTAssertEqual(output.map(\.spelling), ["x", "+", "x"])
        XCTAssertEqual(state.expansionEvents.count, 2)
        XCTAssertEqual(state.expansionEvents[1].arguments.count, 1)
        let first = state.generatedOrigins[output[0].id]
        let last = state.generatedOrigins[output[2].id]
        guard case .argument(let a, _, _, _) = first,
              case .argument(let b, _, _, _) = last else { return XCTFail("Missing argument origins") }
        XCTAssertEqual(a, b)
        XCTAssertEqual(try source.slice(state.sourceSpan(for: a)), "x")
        XCTAssertEqual(state.work.liveDepth, 0)
    }

    func testRecursiveExpansionStopsOnBudgetAndFreshStateRecovers() throws {
        let source = SourceDocument(key: .init(documentID: "loop", revision: 1),
            text: "\\def\\f{\\f}\\f", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init(expansionSteps: 3))
        var cursor = 0
        try state.define(cursor: &cursor)
        var token = state.references[cursor]
        cursor += 1
        for _ in 0..<3 {
            var noArguments = 0
            token = try state.expand(invocation: token, input: [], cursor: &noArguments).tokens[0]
        }
        var noArguments = 0
        XCTAssertThrowsError(try state.expand(invocation: token, input: [], cursor: &noArguments)) { error in
            XCTAssertEqual((error as? TextMacroWorkBudget.Failure)?.dimension, .expansionSteps)
        }
        XCTAssertEqual(state.work.expansionSteps, 3)
        let fresh = try TextMacroFrontendState(source: source, budgets: .init(expansionSteps: 3))
        var freshCursor = 0
        try fresh.define(cursor: &freshCursor)
        XCTAssertEqual(try fresh.expand(cursor: &freshCursor).output.map(\.spelling), ["\\f"])
    }

    func testForgedArgumentSpellingIsRejectedBeforeSubstitution() throws {
        let source = SourceDocument(key: .init(documentID: "forgery", revision: 1),
            text: "\\def\\f#1{#1}\\f{x}", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        var cursor = 0
        try state.define(cursor: &cursor)
        let invocation = state.references[cursor]
        let actualArgument = state.references.last!
        var fakeCursor = 0
        XCTAssertThrowsError(try state.expand(invocation: invocation,
            input: [.init(id: actualArgument.id, spelling: "forged")], cursor: &fakeCursor)) { error in
            XCTAssertEqual(error as? TextMacroArgumentError, .mismatchedArenaToken(actualArgument.id))
        }
        XCTAssertEqual(fakeCursor, 0)
    }

    func testGlobalDefinitionSurvivesScopeAndNewRequestHasNoBinding() throws {
        let source = SourceDocument(key: .init(documentID: "global", revision: 1),
            text: "\\gdef\\f{x}\\f", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        var cursor = 0
        try state.enterScope()
        try state.define(cursor: &cursor)
        try state.leaveScope()
        XCTAssertEqual(try state.expand(cursor: &cursor).output.map(\.spelling), ["x"])
        let fresh = try TextMacroFrontendState(source: source, budgets: .init())
        var invocation = fresh.references.count - 1
        XCTAssertThrowsError(try fresh.expand(cursor: &invocation))
    }
}
