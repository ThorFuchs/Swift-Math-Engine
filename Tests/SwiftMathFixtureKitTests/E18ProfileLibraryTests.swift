import Foundation
import Testing
import SwiftMathFixtureKit
import SwiftMathModel

@Test func e19ProfileLibraryConservesAllOrderedOldObjectsAndBindsOnlyReleasedCards() throws {
    let parent = try FixtureLibrary.loadFeatures(), child = try FixtureLibrary.loadE18Profiles()
    #expect(parent.snapshot.fixtures.count == 218)
    #expect(child.snapshot.fixtures.count == 227)
    #expect(child.groups.count == parent.groups.count + 4)
    #expect(try InspectionEncoding.encode(Array(child.snapshot.fixtures.prefix(218))) == InspectionEncoding.encode(parent.snapshot.fixtures))
    #expect(try InspectionEncoding.encode(Array(child.outline.collections.prefix(parent.outline.collections.count))) == InspectionEncoding.encode(parent.outline.collections))
    #expect(child.admission.parent == FixtureLibraryParent(parent.identity))
    #expect(child.admission.implementationSHA == parent.admission.implementationSHA)
    #expect(child.admission.operationCheckpointSHA == parent.admission.operationCheckpointSHA)
    // Preserve this historical descriptor's three bindings when the public enum
    // acquires later explicit profiles. New associations have their own loader.
    let historicalSelections: [AdmittedNativeSelection] = [.e18Compatibility, .e18OpenTypeScripts, .e18OpenTypeFractions]
    for selection in historicalSelections {
        #expect(try child.admission.nativeCards[selection.rawValue] == AdmittedNativeBinding(selection).cardSHA256.hex)
    }
    #expect(child.admission.nativeCards[AdmittedNativeSelection.e19OpenTypeDelimiters.rawValue] == nil)
    #expect(try FixtureCatalog.load().groups.flatMap(\.fixtures).count == 136)
    #expect(try FixtureLibrary.loadReview().snapshot.fixtures.count == 168)
}

@Test func e21O3LibraryAssociationPreserves227BytesAndRejectsForeignCards() throws {
    let original = try FixtureLibrary.loadE18Profiles()
    let current = try FixtureLibrary.loadE19OpenTypeProfiles()
    #expect(current.snapshot.fixtures.count == 227)
    #expect(try InspectionEncoding.encode(current.snapshot) == InspectionEncoding.encode(original.snapshot))
    #expect(try InspectionEncoding.encode(current.outline) == InspectionEncoding.encode(original.outline))
    #expect(current.identity != original.identity)
    #expect(current.identity.catalogSHA256 == original.identity.catalogSHA256)
    #expect(current.identity.projectionSHA256 == original.identity.projectionSHA256)
    #expect(current.identity.parent == original.identity.parent)
    #expect(current.admission.implementationSHA == original.admission.implementationSHA)
    #expect(current.admission.operationCheckpointSHA == original.admission.operationCheckpointSHA)
    let selections: [AdmittedNativeSelection] = [.e18Compatibility, .e18OpenTypeScripts, .e18OpenTypeFractions, .e19OpenTypeDelimiters]
    for selection in selections {
        try current.validateNativeAssociation(AdmittedNativeBinding(selection))
    }
    let binding = try AdmittedNativeBinding(.e19OpenTypeDelimiters)
    #expect(throws: (any Error).self) { try original.validateNativeAssociation(binding) }

    let encoder = JSONEncoder()
    var changed = try JSONSerialization.jsonObject(with: encoder.encode(current.admission)) as! [String: Any]
    var cards = changed["nativeCards"] as! [String: String]
    cards[binding.selection.rawValue] = try AdmittedNativeBinding(.e18OpenTypeFractions).cardSHA256.hex
    changed["nativeCards"] = cards
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let resources = root.appendingPathComponent("Sources/SwiftMathFixtureKit/Resources")
    let wrong = try FixtureLibrary(snapshotData: Data(contentsOf: resources.appendingPathComponent("fixtures-w19-e18-profiles.json")),
        outlineData: Data(contentsOf: resources.appendingPathComponent("fixture-outline-w19-e18-profiles.json")),
        admissionData: JSONSerialization.data(withJSONObject: changed), preserving: FixtureLibrary.loadFeatures())
    #expect(throws: (any Error).self) { try wrong.validateNativeAssociation(binding) }
}
