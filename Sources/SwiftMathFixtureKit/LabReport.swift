import Foundation

public enum ReferenceState: String, Codable, Sendable {
    case pending, accepted, rejected, failed
}

public struct ReferenceResult: Codable, Equatable, Sendable {
    public var state: ReferenceState
    public var message: String
    public var version: String
    public var fontsReady: Bool

    public init(state: ReferenceState, message: String = "", version: String = "", fontsReady: Bool = false) {
        self.state = state
        self.message = message
        self.version = version
        self.fontsReady = fontsReady
    }

    public static let pending = ReferenceResult(state: .pending)
}

public struct FixtureObservation: Codable, Sendable {
    public let fixtureID: String
    public let source: String
    public let edited: Bool
    public let displayMode: Bool
    public let expected: ReferenceExpectation
    public let reference: ReferenceResult
    public let nativeState: String
    public let comparisonState: String

    public init(fixture: Fixture, source: String, displayMode: Bool, reference: ReferenceResult) {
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
    public var referenceMatchesExpectation: Bool? {
        guard !edited else { return nil }
        switch (expected, reference.state) {
        case (.accept, .accepted), (.reject, .rejected): return true
        case (_, .pending): return nil
        default: return false
        }
    }
}

public struct LabReport: Codable, Sendable {
    public let schemaVersion: Int
    public let evidenceKind: String
    public let catalogVersion: String
    public let groupID: String
    public let host: String
    public let createdAt: String
    public let complete: Bool
    public let observations: [FixtureObservation]

    public init(catalog: FixtureCatalog, groupID: String, observations: [FixtureObservation]) {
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
