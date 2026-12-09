import XCTest
import SwiftMathModel
@testable import SwiftMathTeX

final class TextMacroArgumentScannerTests: XCTestCase {
    private func tape(_ spellings: [String]) -> [TextMacroTokenReference] {
        spellings.enumerated().map { .init(id: UInt32($0.offset), spelling: $0.element) }
    }
    func testUndelimitedSkipsSpaceAndPreservesNestedOwnersAndBraces() throws {
        var work = try TextMacroWorkBudget(limits: .init())
        var cursor = 0
        let found = try TextMacroArgumentScanner.scan(tape([" ", "{", "a", "{", "b", "}", "}", "x"]),
            cursor: &cursor, delimiters: [], work: &work)
        XCTAssertEqual(found.skippedSpaceIDs, [0])
        XCTAssertEqual(found.argumentIDs, [2, 3, 4, 5])
        XCTAssertEqual(found.removedOuterBraceIDs, [1, 6])
        XCTAssertEqual(cursor, 7)
        XCTAssertEqual(work.liveDepth, 0)
        XCTAssertEqual(work.maximumLiveDepth, 2)
    }
    func testDelimitedAllowsEmptyAndDoesNotMatchInsideGroups() throws {
        var work = try TextMacroWorkBudget(limits: .init())
        var cursor = 0
        let found = try TextMacroArgumentScanner.scan(tape(["{", "x", ";", "}", "y", ";", "z"]),
            cursor: &cursor, delimiters: [";"], work: &work)
        XCTAssertEqual(found.argumentIDs, [0, 1, 2, 3, 4])
        XCTAssertEqual(found.delimiterIDs, [5])
        XCTAssertEqual(cursor, 6)
        var emptyCursor = 0
        let empty = try TextMacroArgumentScanner.scan(tape([";", "z"]),
            cursor: &emptyCursor, delimiters: [";"], work: &work)
        XCTAssertEqual(empty.argumentIDs, [])
        XCTAssertEqual(empty.delimiterIDs, [0])
    }
    func testOpeningBraceDelimiterDoesNotLeakScannerDepth() throws {
        var work = try TextMacroWorkBudget(limits: .init())
        var cursor = 0
        let result = try TextMacroArgumentScanner.scan(tape(["x", "{"]), cursor: &cursor,
            delimiters: ["{"], work: &work)
        XCTAssertEqual(result.argumentIDs, [0])
        XCTAssertEqual(result.delimiterIDs, [1])
        XCTAssertEqual(work.liveDepth, 0)
    }
    func testByteExactDelimiterAndBoundedFailure() throws {
        var work = try TextMacroWorkBudget(limits: .init())
        var cursor = 0
        let result = try TextMacroArgumentScanner.scan(tape(["é", "e\u{301}"]),
            cursor: &cursor, delimiters: ["e\u{301}"], work: &work)
        XCTAssertEqual(result.argumentIDs, [0])
        XCTAssertEqual(result.delimiterIDs, [1])
        var limited = try TextMacroWorkBudget(limits: .init(tokens: 1))
        var failedCursor = 0
        XCTAssertThrowsError(try TextMacroArgumentScanner.scan(tape(["x"]),
            cursor: &failedCursor, delimiters: [], work: &limited))
        XCTAssertEqual(failedCursor, 0)
        XCTAssertEqual(limited.tokens, 0)
        XCTAssertEqual(limited.failure?.dimension, .tokens)
    }
    func testMalformedInputReportsRealOffenderAndRecoversOnNewRequest() throws {
        var work = try TextMacroWorkBudget(limits: .init())
        var cursor = 0
        XCTAssertThrowsError(try TextMacroArgumentScanner.scan(tape(["}"]), cursor: &cursor,
            delimiters: [], work: &work)) { error in
            XCTAssertEqual(error as? TextMacroArgumentError, .extraClosingBrace(tokenID: 0))
        }
        var fresh = try TextMacroWorkBudget(limits: .init())
        var freshCursor = 0
        XCTAssertEqual(try TextMacroArgumentScanner.scan(tape(["x"]), cursor: &freshCursor,
            delimiters: [], work: &fresh).argumentIDs, [0])
    }
}
