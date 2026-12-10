import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog


@Test func w19IgnoredBreakWireKeepsOriginalCommandAndOptionalSizeWithoutChangingOldTables() throws {
    let key = SourceKey(documentID: "E19.shared.ignored", revision: 1)
    let command = SourceSpan(source: key, start: 0, end: 2)
    let sizeOrigin = NotationOrigin(spans: [.init(source: key, start: 2, end: 7)])
    let record = try IgnoredDisplayBreak(command: command, size: .init(value: -1, unit: .pt), sizeOrigin: sizeOrigin)
    let old = TableIntent(environment: .equationStar, columnAlignments: [.center])
    let object = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(old)) as? [String: Any])
    #expect(object["ignoredDisplayBreaks"] == nil)
    #expect(try JSONDecoder().decode(TableIntent.self, from: InspectionEncoding.encode(old)).ignoredDisplayBreaks.isEmpty)
    let new = TableIntent(environment: .equationStar, columnAlignments: [.center], ignoredDisplayBreaks: [record])
    #expect(try JSONDecoder().decode(TableIntent.self, from: InspectionEncoding.encode(new)) == new)
    #expect(throws: (any Error).self) { try IgnoredDisplayBreak(command: command, size: .init(value: 1, unit: .pt)) }
    #expect(throws: (any Error).self) { try IgnoredDisplayBreak(command: command, sizeOrigin: sizeOrigin) }
    #expect(throws: (any Error).self) { try IgnoredDisplayBreak(command: command, size: .init(value: .infinity, unit: .pt), sizeOrigin: sizeOrigin) }
}
