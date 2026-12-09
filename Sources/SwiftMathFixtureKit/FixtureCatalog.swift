import Foundation

package enum ReferenceExpectation: String, Codable, Sendable {
    case accept, reject
}

package struct Fixture: Codable, Identifiable, Hashable, Sendable {
    package let id: String
    package let title: String
    package let source: String
    package let note: String
    package let displayMode: Bool
    package let expected: ReferenceExpectation
    package let tags: [String]
}

package struct FixtureGroup: Codable, Identifiable, Sendable {
    package let id: String
    package let title: String
    package let subtitle: String
    package let gate: String
    package let fixtures: [Fixture]
}

package struct ReferencePin: Codable, Sendable {
    package let version: String
    package let commit: String
    package let sourceProfile: String
}

package struct FixtureCatalog: Codable, Sendable {
    package let schemaVersion: Int
    package let catalogVersion: String
    package let reference: ReferencePin
    package let groups: [FixtureGroup]

    package static func load() throws -> Self {
        guard let url = Bundle.module.url(forResource: "fixtures", withExtension: "json") else {
            throw CatalogError.missingResource
        }
        let catalog = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        try catalog.validate()
        return catalog
    }

    package func validate() throws {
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

    package var fixtureCount: Int { groups.reduce(0) { $0 + $1.fixtures.count } }
}

package enum CatalogError: Error, CustomStringConvertible {
    case missingResource
    case invalid(String)
    package var description: String {
        switch self {
        case .missingResource: "Fixture catalogue resource is missing."
        case .invalid(let message): message
        }
    }
}
