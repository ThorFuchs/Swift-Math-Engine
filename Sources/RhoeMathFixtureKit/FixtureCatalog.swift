import Foundation

public enum ReferenceExpectation: String, Codable, Sendable {
    case accept, reject
}

public struct Fixture: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let source: String
    public let note: String
    public let displayMode: Bool
    public let expected: ReferenceExpectation
    public let tags: [String]
}

public struct FixtureGroup: Codable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let gate: String
    public let fixtures: [Fixture]
}

public struct ReferencePin: Codable, Sendable {
    public let version: String
    public let commit: String
    public let sourceProfile: String
}

public struct FixtureCatalog: Codable, Sendable {
    public let schemaVersion: Int
    public let catalogVersion: String
    public let reference: ReferencePin
    public let groups: [FixtureGroup]

    public static func load() throws -> Self {
        guard let url = Bundle.module.url(forResource: "fixtures", withExtension: "json") else {
            throw CatalogError.missingResource
        }
        let catalog = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        try catalog.validate()
        return catalog
    }

    public func validate() throws {
        guard schemaVersion == 1 else { throw CatalogError.invalid("Unknown schema version") }
        guard !groups.isEmpty else { throw CatalogError.invalid("Empty catalogue") }
        var groupIDs = Set<String>()
        var fixtureIDs = Set<String>()
        for group in groups {
            guard groupIDs.insert(group.id).inserted else {
                throw CatalogError.invalid("Duplicate group ID: \(group.id)")
            }
            guard (1...10).contains(group.fixtures.count) else {
                throw CatalogError.invalid("Groups must contain 1...10 fixtures")
            }
            for fixture in group.fixtures {
                guard fixtureIDs.insert(fixture.id).inserted else {
                    throw CatalogError.invalid("Duplicate fixture ID: \(fixture.id)")
                }
                guard !fixture.source.isEmpty else {
                    throw CatalogError.invalid("Empty fixture: \(fixture.id)")
                }
            }
        }
    }

    public var fixtureCount: Int { groups.reduce(0) { $0 + $1.fixtures.count } }
}

public enum CatalogError: Error, CustomStringConvertible {
    case missingResource
    case invalid(String)
    public var description: String {
        switch self {
        case .missingResource: "Fixture catalogue resource is missing."
        case .invalid(let message): message
        }
    }
}
