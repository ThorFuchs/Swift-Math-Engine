import XCTest
import SwiftMathModel
@testable import SwiftMathTeX

final class TextMacroExpansionTests: XCTestCase {
    private func tape(_ text: [String]) -> [TextMacroTokenReference] {
        text.enumerated().map { .init(id: UInt32($0.offset), spelling: $0.element) }
    }
    func testRepeatedArgumentHasDistinctOutputAndOriginalReferences() throws {
        let t = tape(["\\f", "#", "1", "{", "#", "1", "+", "#", "1", "}", "{", "x", "}"])
        let arena = Dictionary(uniqueKeysWithValues: t.map { ($0.id, $0) })
        var work = try TextMacroWorkBudget(limits: .init()), cursor = 0
        let definition = try TextMacroDefinitionScanner.scan(t, cursor: &cursor, work: &work)
        let x = try TextMacroExpansion.expand(definitionID: 7, definition: definition, invocationID: 88,
            arena: arena, input: t, cursor: &cursor, work: &work)
        XCTAssertEqual(x.output.map(\.spelling), ["x", "+", "x"])
        XCTAssertEqual(x.output[0].origin, .argument(tokenID: 11, markerID: 4, numberID: 5, parameter: 1))
        XCTAssertEqual(x.output[2].origin, .argument(tokenID: 11, markerID: 7, numberID: 8, parameter: 1))
        XCTAssertEqual(x.arguments[0].removedOuterBraceIDs, [10, 12])
        XCTAssertEqual(work.expansionSteps, 1)
        XCTAssertEqual(work.referenceMaxExpand, 1)
    }
    func testEmptyDefinitionExpandsToNoArtificialToken() throws {
        let t = tape(["\\f", "{", "}"]), arena = Dictionary(uniqueKeysWithValues: tape(["\\f", "{", "}"]).map { ($0.id, $0) })
        var work = try TextMacroWorkBudget(limits: .init()), cursor = 0
        let definition = try TextMacroDefinitionScanner.scan(t, cursor: &cursor, work: &work)
        let x = try TextMacroExpansion.expand(definitionID: 1, definition: definition, invocationID: 3,
            arena: arena, input: t, cursor: &cursor, work: &work)
        XCTAssertEqual(x.output, [])
        XCTAssertEqual(work.expansionSteps, 1)
        XCTAssertEqual(work.referenceMaxExpand, 1)
    }
    func testDelimitedArgumentAndEscapedHashKeepOrigins() throws {
        let t = tape(["\\f", "#", "1", ";", "{", "#", "#", "#", "1", "}", "x", ";"])
        let arena = Dictionary(uniqueKeysWithValues: t.map { ($0.id, $0) })
        var work = try TextMacroWorkBudget(limits: .init()), cursor = 0
        let d = try TextMacroDefinitionScanner.scan(t, cursor: &cursor, work: &work)
        let x = try TextMacroExpansion.expand(definitionID: 1, definition: d, invocationID: 12,
            arena: arena, input: t, cursor: &cursor, work: &work)
        XCTAssertEqual(x.output.map(\.spelling), ["#", "x"])
        XCTAssertEqual(x.output[0].origin, .escapedHash(firstID: 5, secondID: 6))
        XCTAssertEqual(x.arguments[0].delimiterIDs, [11])
    }
    func testExpansionBudgetFailurePrecedesArgumentConsumption() throws {
        let t = tape(["\\f", "#", "1", "{", "#", "1", "}", "x"])
        let arena = Dictionary(uniqueKeysWithValues: t.map { ($0.id, $0) })
        var scanWork = try TextMacroWorkBudget(limits: .init()), cursor = 0
        let d = try TextMacroDefinitionScanner.scan(t, cursor: &cursor, work: &scanWork)
        var work = try TextMacroWorkBudget(limits: .init(expansionSteps: 1))
        try work.charge(.expansionSteps)
        XCTAssertThrowsError(try TextMacroExpansion.expand(definitionID: 1, definition: d, invocationID: 8,
            arena: arena, input: t, cursor: &cursor, work: &work))
        XCTAssertEqual(cursor, 7)
        XCTAssertEqual(work.referenceMaxExpand, 0)
    }
}
