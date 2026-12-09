import XCTest
import SwiftMathModel
import SwiftMathCatalog
@testable import SwiftMathTeX

final class TextMacroParserCursorTests: XCTestCase {
    private func makeParser(_ text: String, budgets: EngineBudgets = .init()) throws -> (CompatibilityParser, SourceDocument) {
        let source = SourceDocument(key: .init(documentID: "macro-cursor", revision: 1), text: text,
                                    profile: W24Contract.sourceProfile)
        let registry = try RegistrySnapshot.w24EverydaySource()
        let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity,
                                         mode: .inline, budgets: budgets)
        let parser = try CompatibilityParser(request: request, registry: registry,
            lexer: .init(bytes: Array(text.utf8), tokenBudget: budgets.tokens),
            compilerRevision: W24Contract.compilerProducer, fontRecipes: [:])
        return (parser, source)
    }

    func testParserCursorConsumesGeneratedTokensWithOriginalContributors() throws {
        let (parser, source) = try makeParser("\\def\\f#1{#1+#1}\\f{x}")
        let cursor = try parser.makeMacroCursor()
        XCTAssertEqual(parser.cursor, 0)
        XCTAssertEqual(try cursor.peek()?.spelling, "\\def")
        try cursor.executeDefinition()
        let first = try XCTUnwrap(cursor.peek())
        XCTAssertEqual(first.spelling, "x")
        XCTAssertEqual(try cursor.peek()?.id, first.id)
        guard case .generated(let id, _, _, let contributions) = first.location else {
            return XCTFail("Expanded token must have a generated location")
        }
        XCTAssertEqual(id, first.id)
        XCTAssertEqual(try contributions.map(source.slice), ["\\f", "#", "1", "x"])
        XCTAssertEqual(try cursor.consume()?.id, first.id)
        XCTAssertEqual(try cursor.consume()?.spelling, "+")
        XCTAssertEqual(try cursor.consume()?.spelling, "x")
        XCTAssertNil(try cursor.consume())
        XCTAssertEqual(parser.cursor, 0) // the legacy parser is still a separate, frozen selection
    }

    func testExistingSymbolLoweringConsumesGeneratedCursorWithRealContributors() throws {
        let (parser, source) = try makeParser("\\def\\f#1{#1+#1}\\f{x}")
        let cursor = try parser.makeMacroCursor()
        try cursor.executeDefinition()
        let firstID = try XCTUnwrap(parser.consumeMacroSymbol(from: cursor))
        let plusID = try XCTUnwrap(parser.consumeMacroSymbol(from: cursor))
        let lastID = try XCTUnwrap(parser.consumeMacroSymbol(from: cursor))
        let first = parser.builder.nodes[Int(firstID.rawValue)]
        let plus = parser.builder.nodes[Int(plusID.rawValue)]
        let last = parser.builder.nodes[Int(lastID.rawValue)]
        guard case .atom(let firstText, _, _, _) = first.kind,
              case .atom(let plusText, _, _, _) = plus.kind,
              case .atom(let lastText, _, _, _) = last.kind else {
            return XCTFail("Expected the existing symbol lowering")
        }
        XCTAssertEqual([firstText, plusText, lastText], ["x", "+", "x"])
        XCTAssertEqual(try first.origin.spans.map(source.slice), ["\\f", "#", "1", "x"])
        XCTAssertEqual(try plus.origin.spans.map(source.slice), ["\\f", "+"])
        XCTAssertEqual(try last.origin.spans.map(source.slice), ["\\f", "#", "1", "x"])
        XCTAssertTrue(first.origin.expansions.isEmpty) // inspection only, not macro document authority
        XCTAssertNil(try parser.consumeMacroSymbol(from: cursor))
        XCTAssertEqual(parser.cursor, 0) // legacy parser path remains untouched
    }

    func testSymbolLoweringRejectsAnotherParsersCursorWithoutConsumingIt() throws {
        let (first, _) = try makeParser("x")
        let (second, _) = try makeParser("x")
        _ = try first.makeMacroCursor()
        let foreign = try second.makeMacroCursor()
        XCTAssertThrowsError(try first.consumeMacroSymbol(from: foreign))
        XCTAssertEqual(try foreign.consume()?.spelling, "x")
        XCTAssertTrue(first.builder.nodes.isEmpty)
    }

    func testParserCursorUsesActualScopeTransitionsAndLazyDefinitions() throws {
        let (parser, _) = try makeParser("\\def\\f{x}{\\def\\f{y}\\f}\\f")
        let cursor = try parser.makeMacroCursor()
        try cursor.executeDefinition()
        XCTAssertEqual(try cursor.consume()?.spelling, "{")
        try cursor.enterScope()
        try cursor.executeDefinition()
        XCTAssertEqual(try cursor.consume()?.spelling, "y")
        XCTAssertEqual(try cursor.consume()?.spelling, "}")
        try cursor.leaveScope()
        XCTAssertEqual(try cursor.consume()?.spelling, "x")
        XCTAssertNil(try cursor.consume())
    }

    func testCursorFailureCannotResumeAndFreshRequestDoesNotLeakState() throws {
        let (recursive, _) = try makeParser("\\def\\f{\\f}\\f", budgets: .init(expansionSteps: 3))
        let cursor = try recursive.makeMacroCursor()
        try cursor.executeDefinition()
        XCTAssertThrowsError(try cursor.peek())
        XCTAssertThrowsError(try cursor.consume())
        let (fresh, _) = try makeParser("x")
        XCTAssertEqual(try fresh.makeMacroCursor().consume()?.spelling, "x")
    }

    func testArgumentWindowExpandsWithinItsBoundaryAndRetainsBraceOrigins() throws {
        let (parser, source) = try makeParser("\\def\\f#1{#1+#1}{\\f{x}}z")
        let cursor = try parser.makeMacroCursor()
        try cursor.executeDefinition()
        let origin = try cursor.openArgument()
        XCTAssertEqual(origin.outerBraces.count, 2)
        let braces = try origin.outerBraces.map { location -> String in
            guard case .authored(let span) = location else { throw ContractError.invalid("Expected authored brace") }
            return try source.slice(span)
        }
        XCTAssertEqual(braces, ["{", "}"])
        XCTAssertEqual(try cursor.consume()?.spelling, "x")
        XCTAssertEqual(try cursor.consume()?.spelling, "+")
        XCTAssertEqual(try cursor.consume()?.spelling, "x")
        XCTAssertNil(try cursor.peek())
        XCTAssertTrue(cursor.isAtArgumentEnd)
        try cursor.closeArgument()
        XCTAssertEqual(try cursor.consume()?.spelling, "z")
        XCTAssertNil(try cursor.consume())
        XCTAssertFalse(cursor.isAtArgumentEnd)
    }

    func testNestedAndEmptyArgumentBoundariesDoNotExposeTail() throws {
        let (parser, _) = try makeParser("{{x}y}{}z")
        let cursor = try parser.makeMacroCursor()
        _ = try cursor.openArgument()
        _ = try cursor.openArgument()
        XCTAssertEqual(try cursor.consume()?.spelling, "x")
        XCTAssertNil(try cursor.consume())
        try cursor.closeArgument()
        XCTAssertEqual(try cursor.consume()?.spelling, "y")
        XCTAssertNil(try cursor.peek())
        try cursor.closeArgument()
        let empty = try cursor.openArgument()
        XCTAssertEqual(empty.outerBraces.count, 2)
        XCTAssertTrue(cursor.isAtArgumentEnd)
        try cursor.closeArgument()
        XCTAssertEqual(try cursor.consume()?.spelling, "z")
    }

    func testArgumentCannotReadPastBoundaryOrResumeAfterFailure() throws {
        let (parser, _) = try makeParser("\\def\\f#1{#1}{\\f}x")
        let cursor = try parser.makeMacroCursor()
        try cursor.executeDefinition()
        _ = try cursor.openArgument()
        XCTAssertThrowsError(try cursor.peek()) // x belongs to the caller's tail, not f's argument
        XCTAssertThrowsError(try cursor.closeArgument())
        let (fresh, _) = try makeParser("x")
        XCTAssertEqual(try fresh.makeMacroCursor().consume()?.spelling, "x")
        let (earlyParser, _) = try makeParser("{xy}z")
        let early = try earlyParser.makeMacroCursor()
        _ = try early.openArgument()
        XCTAssertThrowsError(try early.closeArgument())
        XCTAssertThrowsError(try early.consume())
    }

    func testSymbolBindingRequiresTheMostRecentlyConsumedToken() throws {
        let (firstParser, _) = try makeParser("x+y")
        let first = try firstParser.makeMacroCursor()
        let preview = try XCTUnwrap(first.peek())
        XCTAssertThrowsError(try first.bindConsumedSymbol(node: .init(rawValue: 0), tokenID: preview.id))
        XCTAssertThrowsError(try first.consume())

        let (secondParser, _) = try makeParser("x+y")
        let second = try secondParser.makeMacroCursor()
        let old = try XCTUnwrap(second.consume())
        _ = try XCTUnwrap(second.consume())
        XCTAssertThrowsError(try second.bindConsumedSymbol(node: .init(rawValue: 0), tokenID: old.id))
        XCTAssertThrowsError(try second.consume())
    }

    func testCursorAttachesOnlyOnceAtTheStartOfTheParserTape() throws {
        let (parser, _) = try makeParser("x+y")
        let cursor = try parser.makeMacroCursor()
        XCTAssertThrowsError(try parser.makeMacroCursor())
        XCTAssertEqual(try cursor.consume()?.spelling, "x")
        let (advanced, _) = try makeParser("x+y")
        advanced.cursor = 1
        XCTAssertThrowsError(try advanced.makeMacroCursor())
        let (windowed, _) = try makeParser("x+y")
        windowed.limit = 1
        XCTAssertThrowsError(try windowed.makeMacroCursor())
    }

    func testLookaheadCannotCrossScopeChange() throws {
        let (parser, _) = try makeParser("{x}")
        let cursor = try parser.makeMacroCursor()
        XCTAssertEqual(try cursor.peek()?.spelling, "{")
        XCTAssertThrowsError(try cursor.enterScope())
        XCTAssertThrowsError(try cursor.consume())
        let (fresh, _) = try makeParser("x")
        XCTAssertEqual(try fresh.makeMacroCursor().consume()?.spelling, "x")
    }
}
