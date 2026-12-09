import Foundation

package enum ReferenceState: String, Codable, Sendable {
    case pending, accepted, rejected, failed
}

package struct ReferenceResult: Codable, Equatable, Sendable {
    package var state: ReferenceState
    package var message: String
    package var version: String
    package var fontsReady: Bool

    package init(state: ReferenceState, message: String = "", version: String = "", fontsReady: Bool = false) {
        self.state = state
        self.message = message
        self.version = version
        self.fontsReady = fontsReady
    }

    package static let pending = ReferenceResult(state: .pending)
}

package struct FixtureObservation: Codable, Sendable {
    package let fixtureID: String
    package let source: String
    package let edited: Bool
    package let displayMode: Bool
    package let expected: ReferenceExpectation
    package let reference: ReferenceResult
    package let nativeState: String
    package let comparisonState: String

    package init(fixture: Fixture, source: String, displayMode: Bool, reference: ReferenceResult) {
        fixtureID = fixture.id
        self.source = source
        edited = !source.utf8.elementsEqual(fixture.source.utf8)
        self.displayMode = displayMode
        expected = fixture.expected
        self.reference = reference
        nativeState = "notImplemented"
        comparisonState = "notRun"
    }

    // A reference expectation is meaningful only for the unchanged fixture.
    package var referenceMatchesExpectation: Bool? {
        guard !edited else { return nil }
        switch (expected, reference.state) {
        case (.accept, .accepted), (.reject, .rejected): return true
        case (_, .pending): return nil
        default: return false
        }
    }
}

package struct LabReport: Codable, Sendable {
    package let schemaVersion: Int
    package let evidenceKind: String
    package let catalogVersion: String
    package let groupID: String
    package let host: String
    package let createdAt: String
    package let complete: Bool
    package let observations: [FixtureObservation]

    package init(catalog: FixtureCatalog, groupID: String, observations: [FixtureObservation]) {
        schemaVersion = 1
        evidenceKind = "lab-reference-smoke"
        catalogVersion = catalog.catalogVersion
        self.groupID = groupID
        host = ProcessInfo.processInfo.operatingSystemVersionString
        createdAt = ISO8601DateFormatter().string(from: Date())
        self.observations = observations
        complete = observations.allSatisfy { $0.reference.state != .pending }
    }
}
