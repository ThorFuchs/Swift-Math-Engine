import Foundation

/// E-reviewed corpus identity, not a second fixture catalogue. Whole-file SHA256
/// and baseline object conservation are checked by script/catalog_admission.py.
/// Swift consumers retain exact revision/pin/ID/group guards; contract specimens
/// additionally verify every source byte/span they consume.
public struct FixtureCatalogAdmission: Decodable, Sendable {
    public let revision: String
    public let catalogVersion: String
    public let catalogSHA256: String
    public let fixtureCount: Int
    public let reference: ReferencePin
    public let groupSizes: [String: Int]
    private let baselineFixtureObjectSHA256: [String: String]
    public let addedFixtureIDs: [String]

    public static func current() throws -> Self {
        guard let url = Bundle.module.url(forResource: "catalog-admission", withExtension: "json") else {
            throw CatalogError.missingResource
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }

    public func validate(_ catalog: FixtureCatalog) throws {
        try catalog.validate()
        let fixtures = catalog.groups.flatMap(\.fixtures)
        let expected = Set(baselineFixtureObjectSHA256.keys).union(addedFixtureIDs)
        guard catalog.catalogVersion == catalogVersion,
              catalog.fixtureCount == fixtureCount, expected.count == fixtureCount,
              Set(fixtures.map(\.id)) == expected,
              Dictionary(uniqueKeysWithValues: catalog.groups.map { ($0.id, $0.fixtures.count) }) == groupSizes,
              catalog.reference.version == reference.version,
              catalog.reference.commit == reference.commit,
              catalog.reference.sourceProfile == reference.sourceProfile else {
            throw CatalogError.invalid("Catalogue does not match the explicitly reviewed admission")
        }
    }
}
