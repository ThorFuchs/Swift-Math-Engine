import XCTest
import SwiftMathModel
@testable import SwiftMathTeX

final class TextMacroCommandScannerTests: XCTestCase {
    private func scan(_ spellings: [String], tokenLimit: Int = 10_000) throws -> TextMacroScannedDefinition {
        let tokens = spellings.enumerated().map { TextMacroTokenReference(id: UInt32($0.offset), spelling: $0.element) }
        let arena = Dictionary(uniqueKeysWithValues: tokens.map { ($0.id, $0) })
        var input = TextMacroArrayInput(tokens: tokens, cursor: 0)
        var work = try TextMacroWorkBudget(limits: .init(tokens: tokenLimit))
        return try TextMacroCommandScanner.scan(&input, work: &work, arena: arena)
    }
    func testLiteralArityRetainsActualTokensWithoutSyntheticSignature() throws {
        let definition = try scan(["{", "\\f", "}", "[", "1", "]", "{", "#", "1", "^", "2", "}"])
        XCTAssertEqual(definition.nameID, 1)
        XCTAssertEqual(definition.declaredArity, 1)
        XCTAssertEqual(definition.parameterCount, 1)
        XCTAssertEqual(definition.parameterMarkerIDs, [])
        XCTAssertEqual(definition.parameterNumberIDs, [])
        XCTAssertEqual(definition.arityTokenIDs, [3, 4, 5])
        XCTAssertEqual(definition.declarationName?.removedOuterBraceIDs, [0, 2])
        XCTAssertEqual(definition.body.argumentIDs, [7, 8, 9, 10])
        XCTAssertEqual(definition.delimiters, [[], []])
    }
    func testZeroArityMalformedAndBudgetAreBounded() throws {
        XCTAssertEqual(try scan(["\\f", "{", "x", "}"]).parameterCount, 0)
        for tokens in [["{", "\\f", "x", "}", "{", "x", "}"],
                       ["\\f", "[", "1", "0", "]", "{", "x", "}"],
                       ["\\f", "[", "x", "]", "{", "x", "}"],
                       ["\\f", "[", "1", "{", "x", "}"]] {
            XCTAssertThrowsError(try scan(tokens))
        }
        XCTAssertThrowsError(try scan(["\\f", "{", "x", "}"], tokenLimit: 1))
        XCTAssertEqual(try scan(["\\f", "{", "y", "}"]).body.argumentIDs, [2])
    }
}
