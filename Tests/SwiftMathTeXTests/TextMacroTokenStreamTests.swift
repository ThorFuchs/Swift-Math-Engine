import XCTest
import SwiftMathModel
@testable import SwiftMathTeX

final class TextMacroTokenStreamTests: XCTestCase {
    private func token(_ id: UInt32, _ text: String) -> TextMacroTokenReference { .init(id: id, spelling: text) }

    func testTokenIdentityAndExpansionEqualityAreUTF8Exact() {
        let composed = "é", decomposed = "e\u{301}"
        XCTAssertEqual(composed, decomposed) // Swift String equality is canonically equivalent.
        XCTAssertNotEqual(token(7, composed), token(7, decomposed))
        XCTAssertEqual(token(7, composed), token(7, composed))
        XCTAssertNotEqual(token(7, composed), token(8, composed))
        let left = TextMacroExpansionToken(spelling: composed, origin: .template(tokenID: 2))
        let right = TextMacroExpansionToken(spelling: decomposed, origin: .template(tokenID: 2))
        XCTAssertNotEqual(left, right)
        XCTAssertEqual(left, TextMacroExpansionToken(spelling: composed, origin: .template(tokenID: 2)))
    }

    func testExpansionChunkPrecedesUnconsumedTailAndReleasesFrames() throws {
        var work = try TextMacroWorkBudget(limits: .init())
        var stream = TextMacroTokenStream()
        try stream.push([token(0,"a"), token(1,"b")], work: &work)
        XCTAssertEqual(try stream.pop(work: &work)?.id, 0)
        try stream.push([token(2,"x"), token(3,"y")], work: &work)
        XCTAssertEqual(try stream.pop(work: &work)?.id, 2)
        XCTAssertEqual(try stream.pop(work: &work)?.id, 3)
        XCTAssertEqual(try stream.pop(work: &work)?.id, 1)
        XCTAssertNil(try stream.pop(work: &work))
        XCTAssertEqual(work.liveDepth, 0)
        XCTAssertEqual(work.maximumLiveDepth, 2)
    }

    func testEmptyExpansionDoesNotCreateFrameAndFailedPushIsAtomic() throws {
        var work = try TextMacroWorkBudget(limits: .init(tokens: 2, depth: 1))
        var stream = TextMacroTokenStream()
        try stream.push([], work: &work)
        XCTAssertTrue(stream.isEmpty)
        try stream.push([token(0,"a")], work: &work)
        XCTAssertThrowsError(try stream.push([token(1,"x"), token(2,"y")], work: &work))
        XCTAssertEqual(stream.peek()?.id, 0)
        XCTAssertEqual(work.failure?.dimension, .tokens)
    }

    func testDepthFailureDoesNotInstallAnotherFrame() throws {
        var work = try TextMacroWorkBudget(limits: .init(tokens: 10, depth: 1))
        var stream = TextMacroTokenStream()
        try stream.push([token(0,"a")], work: &work)
        XCTAssertThrowsError(try stream.push([token(1,"x")], work: &work))
        XCTAssertEqual(stream.peek()?.id, 0)
        XCTAssertEqual(work.failure?.dimension, .depth)
    }
}
