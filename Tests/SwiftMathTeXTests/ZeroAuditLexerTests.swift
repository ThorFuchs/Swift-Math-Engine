import XCTest
import Foundation
@testable import SwiftMathTeX

final class ZeroAuditLexerTests: XCTestCase {
    struct Input: Decodable { struct Case: Decodable { let id, source: String }; let cases: [Case] }
    struct Token: Encodable { let spelling: String; let startUTF8, endUTF8: Int }
    struct Row: Encodable { let id, source, status: String; let tokens: [Token]; let error: String? }
    func testLexerAudit() throws {
        guard let path = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/lexer-audit" }) else { throw XCTSkip("Explicit audit output directory is required") }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let input = try JSONDecoder().decode(Input.self, from: Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/TeX/LEXER_CASES.json")))
        XCTAssertEqual(input.cases.count, 20); XCTAssertEqual(Set(input.cases.map(\.id)).count, 20)
        var rows: [Row] = []
        for item in input.cases {
            let lexer = TeXLexer(bytes: Array(item.source.utf8), tokenBudget: 1000)
            do {
                let tokens = try lexer.scan().map { Token(spelling: lexer.spelling($0), startUTF8: $0.range.lowerBound, endUTF8: $0.range.upperBound) }
                rows.append(.init(id: item.id, source: item.source, status: "scanned", tokens: tokens, error: nil))
            } catch let error as TeXFailure { rows.append(.init(id: item.id, source: item.source, status: "rejected", tokens: [], error: error.message)) }
            catch { rows.append(.init(id: item.id, source: item.source, status: "threw", tokens: [], error: String(describing: error))) }
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(rows).write(to: URL(fileURLWithPath: path).appendingPathComponent("lexer-observed.json"), options: .withoutOverwriting)
    }
}
