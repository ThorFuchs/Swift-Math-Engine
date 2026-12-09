import Testing
import Foundation
@testable import SwiftMathFixtureKit

@Test func fixtureCatalogueIsCompleteAndUnique() throws {
    let catalog = try FixtureCatalog.load()
    try catalog.validate()
    let admission = try FixtureCatalogAdmission.current()
    try admission.validate(catalog)
    #expect(catalog.groups.count == 16)
    #expect(catalog.fixtureCount == 136)
    #expect(catalog.catalogVersion == "seed-2026-10-21.2")
    #expect(admission.catalogSHA256 == "a31b8ae120eb621733269e987ec22fbe85ef49ac8f6ac93d66b38a7d39169279")
    #expect(catalog.reference.version == "0.19.0")
}

@Test func renderingIsNotAComparisonPass() throws {
    let fixture = try FixtureCatalog.load().groups[0].fixtures[0]
    let observation = FixtureObservation(
        fixture: fixture, source: fixture.source, displayMode: fixture.displayMode,
        reference: .init(state: .accepted, version: "0.19.0", fontsReady: true)
    )
    #expect(observation.referenceMatchesExpectation == true)
    #expect(observation.nativeState == "notImplemented")
    #expect(observation.comparisonState == "notRun")
}

@Test func editedSourceDoesNotInheritFixtureExpectation() throws {
    let fixture = try FixtureCatalog.load().groups[0].fixtures[0]
    let observation = FixtureObservation(
        fixture: fixture, source: "changed", displayMode: true,
        reference: .init(state: .accepted)
    )
    #expect(observation.referenceMatchesExpectation == nil)
}

@Test func unreviewedCatalogueRevisionCannotEnterContractFixtures() throws {
    let catalog = try FixtureCatalog.load()
    let unreviewed = FixtureCatalog(schemaVersion: catalog.schemaVersion, catalogVersion: "seed-2026-10-21.3",
        reference: catalog.reference, groups: catalog.groups)
    #expect(throws: CatalogError.self) { try FixtureCatalogAdmission.current().validate(unreviewed) }
}

@Test func duplicateFixtureDoesNotSatisfyReviewedIdentityEvenAtCorrectCount() throws {
    let catalog = try FixtureCatalog.load()
    var groups = catalog.groups
    let group = groups[0]
    var fixtures = group.fixtures
    fixtures[fixtures.count - 1] = fixtures[0]
    groups[0] = FixtureGroup(id: group.id, title: group.title, subtitle: group.subtitle, gate: group.gate, fixtures: fixtures)
    let malformed = FixtureCatalog(schemaVersion: catalog.schemaVersion, catalogVersion: catalog.catalogVersion,
        reference: catalog.reference, groups: groups)
    #expect(throws: CatalogError.self) { try FixtureCatalogAdmission.current().validate(malformed) }
}

// A local value-only Unicode control, not a catalogue revision or parser fixture.
@Test func canonicallyEquivalentSourceIsStillAnExactByteEdit() throws {
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(#"{"id":"unicode-control","title":"control","source":"é","note":"test-only","displayMode":false,"expected":"accept","tags":[]}"#.utf8))
    let decomposed = "e\u{301}"
    #expect(decomposed == fixture.source) // Swift canonical equality would lose this edit.
    #expect(!decomposed.utf8.elementsEqual(fixture.source.utf8))
    let edited = FixtureObservation(fixture: fixture, source: decomposed, displayMode: false,
                                    reference: .init(state: .accepted))
    #expect(edited.edited && edited.referenceMatchesExpectation == nil)
    let reset = FixtureObservation(fixture: fixture, source: fixture.source, displayMode: false,
                                   reference: .init(state: .accepted))
    #expect(!reset.edited && reset.referenceMatchesExpectation == true)
}
