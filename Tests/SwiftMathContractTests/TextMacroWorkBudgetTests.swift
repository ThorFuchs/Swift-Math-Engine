import XCTest
@testable import SwiftMathModel

final class TextMacroWorkBudgetTests: XCTestCase {
    func testFirstFailureIsTerminalAndDoesNotCommitOrRefund() throws {
        var work = try TextMacroWorkBudget(limits: .init(tokens: 3, expansionSteps: 2, depth: 2))
        try work.charge(.tokens, amount: 2)
        try work.charge(.expansionSteps)
        XCTAssertThrowsError(try work.charge(.tokens, amount: Int.max)) { error in
            XCTAssertEqual(error as? TextMacroWorkBudget.Failure,
                .init(dimension: .tokens, consumed: 2, remaining: 1, attempted: Int.max))
        }
        XCTAssertEqual(work.tokens, 2)
        XCTAssertEqual(work.expansionSteps, 1)
        XCTAssertThrowsError(try work.charge(.nodes)) { error in
            XCTAssertEqual(error as? TextMacroWorkBudget.Failure, work.failure)
        }
        XCTAssertEqual(work.nodes, 0)
    }

    func testIndependentReferenceCeilingAndLiveFrameAccounting() throws {
        var work = try TextMacroWorkBudget(limits: .init(tokens: 4, expansionSteps: 2, depth: 2))
        try work.charge(.referenceMaxExpand, amount: 1_000)
        try work.charge(.depth, amount: 2)
        try work.leaveFrames()
        try work.charge(.depth)
        XCTAssertEqual(work.maximumLiveDepth, 2)
        XCTAssertEqual(work.liveDepth, 2)
        XCTAssertEqual(work.expansionSteps, 0)
        XCTAssertThrowsError(try work.charge(.referenceMaxExpand)) { error in
            XCTAssertEqual((error as? TextMacroWorkBudget.Failure)?.dimension, .referenceMaxExpand)
        }
        XCTAssertEqual(work.referenceMaxExpand, 1_000)
    }

    func testInvalidUseAndFreshRequestRecovery() throws {
        var work = try TextMacroWorkBudget(limits: .init(tokens: 1))
        XCTAssertThrowsError(try work.charge(.tokens, amount: -1))
        XCTAssertThrowsError(try work.leaveFrames())
        XCTAssertNil(work.failure)
        try work.charge(.tokens)
        XCTAssertThrowsError(try work.charge(.tokens))
        var fresh = try TextMacroWorkBudget(limits: .init(tokens: 1))
        try fresh.charge(.tokens)
        XCTAssertEqual(fresh.tokens, 1)
        XCTAssertNil(fresh.failure)
    }
}
