import XCTest
import SwiftMathModel
@testable import SwiftMathTeX

final class TextMacroDefinitionScannerTests: XCTestCase {
    private func tape(_ spellings: [String]) -> [TextMacroTokenReference] {
        spellings.enumerated().map { .init(id: UInt32($0.offset), spelling: $0.element) }
    }
    func testOrderedParametersDelimitersAndUnexpandedBody() throws {
        var work = try TextMacroWorkBudget(limits: .init()), cursor = 0
        let x = try TextMacroDefinitionScanner.scan(tape(["\\f", "#", "1", ",", "#", "2", ";", "{", "#", "2", "#", "1", "}", "x"]), cursor: &cursor, work: &work)
        XCTAssertEqual(x.nameID, 0)
        XCTAssertEqual(x.parameterMarkerIDs, [1, 4])
        XCTAssertEqual(x.parameterNumberIDs, [2, 5])
        XCTAssertEqual(x.delimiters, [[], [3], [6]])
        XCTAssertEqual(x.body.argumentIDs, [8, 9, 10, 11])
        XCTAssertEqual(x.body.removedOuterBraceIDs, [7, 12])
        XCTAssertEqual(cursor, 13)
    }
    func testEmptyDefinitionAndTerminalHashBraceRemainRealTokens() throws {
        var work = try TextMacroWorkBudget(limits: .init()), cursor = 0
        let x = try TextMacroDefinitionScanner.scan(tape(["\\f", "#", "{", "}"]), cursor: &cursor, work: &work)
        XCTAssertEqual(x.delimiters, [[2]])
        XCTAssertEqual(x.terminalHashID, 1)
        XCTAssertEqual(x.terminalInsertedBraceID, 2)
        XCTAssertEqual(x.body.argumentIDs, [])
        XCTAssertEqual(x.body.removedOuterBraceIDs, [2, 3])
    }
    func testTenthCharacterIsLiteralDelimiterAfterParameterOne() throws {
        var work = try TextMacroWorkBudget(limits: .init()), cursor = 0
        let x = try TextMacroDefinitionScanner.scan(tape(["\\f", "#", "1", "0", "{", "x", "}"]), cursor: &cursor, work: &work)
        XCTAssertEqual(x.delimiters, [[], [3]])
        XCTAssertEqual(x.parameterNumberIDs, [2])
    }
    func testMalformedAndBudgetFailuresThenFreshRecovery() throws {
        var work = try TextMacroWorkBudget(limits: .init()), cursor = 0
        XCTAssertThrowsError(try TextMacroDefinitionScanner.scan(tape(["\\f", "#", "2", "{", "}"]), cursor: &cursor, work: &work)) { error in
            XCTAssertEqual(error as? TextMacroDefinitionError, .outOfOrderParameter(tokenID: 2))
        }
        var bounded = try TextMacroWorkBudget(limits: .init(tokens: 1)), boundedCursor = 0
        XCTAssertThrowsError(try TextMacroDefinitionScanner.scan(tape(["\\f", "{", "}"]), cursor: &boundedCursor, work: &bounded))
        XCTAssertEqual(boundedCursor, 0)
        var fresh = try TextMacroWorkBudget(limits: .init()), freshCursor = 0
        let x = try TextMacroDefinitionScanner.scan(tape(["\\f", "{", "}"]), cursor: &freshCursor, work: &fresh)
        XCTAssertEqual(x.body.argumentIDs, [])
    }
}
