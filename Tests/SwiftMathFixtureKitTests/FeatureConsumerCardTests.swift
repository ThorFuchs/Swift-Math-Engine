import Foundation
import Testing
import SwiftMathModel
@testable import SwiftMathFixtureKit

private func featureCardData() throws -> Data {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/Admission/E17_CONSUMER_RUNTIME_CARD.json"))
}

@Test func featureConsumerBindsActualEngineAndRefusesUnreleasedBytes() throws {
    let data = try featureCardData()
    let card = try FeatureConsumerRuntimeCard.validate(data)
    #expect(card.registry.revision == "E16.features-primary-dotless.v1")
    #expect(card.resources.fonts.count == 19)
    #expect(card.resources.stage == .observed)
    var changed = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let controls: [(String, Any)] = [("implementationSHA", "89e6990bc1c8b718ffebc0be04c120e6ea2ff846"),
                                      ("resources", NSNull()), ("registry", []),
                                      ("operationCheckpointSHA", 5)]
    for (key, value) in controls {
        var wrong = changed; wrong[key] = value
        #expect(throws: (any Error).self) {
            try FeatureConsumerRuntimeCard.validate(JSONSerialization.data(withJSONObject: wrong))
        }
    }
    changed.removeValue(forKey: "resources")
    #expect(throws: (any Error).self) { try FeatureConsumerRuntimeCard.validate(JSONSerialization.data(withJSONObject: changed)) }
    #expect(throws: (any Error).self) { try FeatureConsumerRuntimeCard.validate(Data("[]".utf8)) }
}

@Test func featureLibraryPreservesParentAndOldLoader() throws {
    let parent = try FixtureLibrary.loadReview(), child = try FixtureLibrary.loadFeatures()
    #expect(parent.snapshot.fixtures.count == 168)
    #expect(child.snapshot.fixtures.count == 218)
    #expect(child.groups.count == 47)
    #expect(child.identity.parent == FixtureLibraryParent(parent.identity))
    #expect(child.outline.collections.flatMap(\.groups).reduce(0) { $0 + $1.fixtureIDs.count } == 359)
    #expect(child.admission.nativeCards[FeatureConsumerRuntimeCard.context] == FeatureConsumerRuntimeCard.cardSHA256)
    for group in parent.groups {
        #expect(try child.membershipSHA256(groupID: group.id) == parent.membershipSHA256(groupID: group.id))
    }
}
