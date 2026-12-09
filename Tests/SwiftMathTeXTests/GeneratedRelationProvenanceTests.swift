import XCTest
import SwiftMathModel
@testable import SwiftMathTeX

final class GeneratedRelationProvenanceTests: XCTestCase {
    func testGeneratedRelationBindsTheActualConsumedTokenAndContributors() throws {
        let source = SourceDocument(key: .init(documentID: "generated-relation", revision: 1),
                                    text: #"\def\f{\neq}\f"#, profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        let cursor = try TextMacroParserCursor(state: state)
        try cursor.executeDefinition()
        let token = try XCTUnwrap(cursor.consume())
        XCTAssertEqual(token.spelling, #"\neq"#)
        guard case .generated(let id, let eventIndex, _, let contributors) = token.location else {
            return XCTFail("The macro product must not acquire an invented authored span")
        }
        XCTAssertEqual(id, token.id)
        XCTAssertEqual(eventIndex, 0)
        XCTAssertEqual(try contributors.map(source.slice), [#"\f"#, #"\neq"#])
        let node = NodeID(rawValue: 4)
        try cursor.bindDirectRelation(node: node, tokenID: token.id)
        let trace = try state.tokenTrace()
        XCTAssertTrue(trace.lifecycle.contains(.directRelation(node: node, tokenID: token.id, scope: nil)))
        XCTAssertEqual(trace.generated.first(where: { $0.id == id })?.eventIndex, eventIndex)
        XCTAssertThrowsError(try state.sourceSpan(for: id))
    }

    func testRelationBindingRejectsNonRelationAndWrongConsumedToken() throws {
        let source = SourceDocument(key: .init(documentID: "non-relation", revision: 1),
                                    text: "x", profile: W24Contract.sourceProfile)
        let state = try TextMacroFrontendState(source: source, budgets: .init())
        let cursor = try TextMacroParserCursor(state: state)
        let token = try XCTUnwrap(cursor.consume())
        XCTAssertThrowsError(try cursor.bindDirectRelation(node: .init(rawValue: 0), tokenID: token.id))
        let other = try TextMacroFrontendState(source: source, budgets: .init())
        let otherCursor = try TextMacroParserCursor(state: other)
        let otherToken = try XCTUnwrap(otherCursor.consume())
        XCTAssertThrowsError(try otherCursor.bindDirectRelation(node: .init(rawValue: 0), tokenID: otherToken.id + 1))
    }
}
