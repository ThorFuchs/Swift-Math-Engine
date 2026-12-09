import XCTest
import SwiftMathModel
@testable import SwiftMathTeX

final class TextMacroNamespaceTests: XCTestCase {
    func testGlobalAssignmentRetainsInnermostUndoForLaterLocalWrite() throws {
        var work = try TextMacroWorkBudget(limits: .init())
        var ns = TextMacroNamespace()
        try ns.enterScope(work: &work)
        try ns.assign("\\x", meaning: .authored(1), global: true, work: &work)
        XCTAssertEqual(work.tokens, 4) // scope, binding, global scope walk and retained undo
        try ns.assign("\\x", meaning: .authored(2), global: false, work: &work)
        XCTAssertEqual(work.tokens, 5) // the global undo record already exists
        try ns.leaveScope(work: &work)
        XCTAssertEqual(ns.lookup("\\x"), .authored(1))
    }

    func testNestedLocalAndGlobalAssignmentsRestoreActualMeanings() throws {
        var work = try TextMacroWorkBudget(limits: .init())
        var ns = TextMacroNamespace()
        try ns.assign("\\x", meaning: .authored(0), global: false, work: &work)
        try ns.enterScope(work: &work)
        try ns.assign("\\x", meaning: .authored(1), global: false, work: &work)
        try ns.enterScope(work: &work)
        try ns.assign("\\x", meaning: .frozenToken(5), global: false, work: &work)
        try ns.leaveScope(work: &work)
        XCTAssertEqual(ns.lookup("\\x"), .authored(1))
        try ns.enterScope(work: &work)
        try ns.assign("\\x", meaning: .primitive(.relax), global: true, work: &work)
        try ns.assign("\\x", meaning: .authored(2), global: false, work: &work)
        try ns.leaveScope(work: &work)
        XCTAssertEqual(ns.lookup("\\x"), .primitive(.relax))
        try ns.leaveScope(work: &work)
        XCTAssertEqual(ns.lookup("\\x"), .primitive(.relax))
        XCTAssertEqual(work.liveDepth, 0)
    }

    func testEmptyAuthoredBindingAndByteExactNamesAreNotCollapsed() throws {
        var work = try TextMacroWorkBudget(limits: .init())
        var ns = TextMacroNamespace()
        try ns.enterScope(work: &work)
        try ns.assign("é", meaning: .authored(0), global: false, work: &work)
        XCTAssertEqual(ns.lookup("é"), .authored(0))
        XCTAssertNil(ns.lookup("e\u{301}"))
        try ns.leaveScope(work: &work)
        XCTAssertNil(ns.lookup("é"))
    }

    func testFailedAssignmentDoesNotChangeNamespaceAndFreshRequestRecovers() throws {
        var work = try TextMacroWorkBudget(limits: .init(tokens: 2))
        var ns = TextMacroNamespace()
        try ns.enterScope(work: &work)
        XCTAssertThrowsError(try ns.assign("\\x", meaning: .authored(0), global: false, work: &work))
        XCTAssertNil(ns.lookup("\\x"))
        XCTAssertEqual(work.tokens, 1)
        var freshWork = try TextMacroWorkBudget(limits: .init(tokens: 3))
        var fresh = TextMacroNamespace()
        try fresh.enterScope(work: &freshWork)
        try fresh.assign("\\x", meaning: .authored(0), global: false, work: &freshWork)
        XCTAssertEqual(fresh.lookup("\\x"), .authored(0))
    }
}
