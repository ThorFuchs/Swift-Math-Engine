import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog

@Test func w19ConvergenceManifestPreservesAllOldDataAndMakesTargetExplicit() throws {
    let old = try RegistrySnapshot.featuresDisplayDotlessV2ManifestData()
    let new = try RegistrySnapshot.featuresConvergenceDotlessManifestData()
    var a = try #require(JSONSerialization.jsonObject(with: old) as? [String: Any])
    var b = try #require(JSONSerialization.jsonObject(with: new) as? [String: Any])
    #expect(a.removeValue(forKey: "revision") as? String == "E18.features-display-dotless.v2")
    #expect(b.removeValue(forKey: "revision") as? String == "E19.features-display-dotless.v1")
    #expect(try JSONSerialization.data(withJSONObject: a, options: .sortedKeys) == JSONSerialization.data(withJSONObject: b, options: .sortedKeys))
    #expect(try RegistrySnapshot.featuresConvergenceDotless().identity == FeatureContract.convergenceSourceRegistry)
    #expect(try RegistrySnapshot.featuresDisplayDotlessV2().identity != FeatureContract.convergenceSourceRegistry)
    #expect(CoreTarget.convergenceW19 != .candidate2025)
}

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
