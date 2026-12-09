import Foundation
import SwiftMathModel

public struct TableRegistry: Codable, Hashable, Sendable {
    public let contractRevision: String
    public let environments: [TableEnvironment]
    public let evidencePath: String
    public let evidenceBlobSHA: String
    public func validate() throws {
        guard contractRevision == TableContract.revision, !environments.isEmpty,
              Set(environments).count == environments.count,
              evidencePath == "src/environments/array.ts",
              evidenceBlobSHA == "1808d45892337e9c8ce4c5beab8348078d81bad8" else {
            throw ContractError.invalid("Unknown finite table contract/source selection")
        }
    }
}

extension RegistrySnapshot {
    public func tableSelection() throws -> TableSelection {
        guard ((manifest.schemaVersion == TableContract.schemaVersion && manifest.atomContractRevision == TableContract.revision)
                || (manifest.schemaVersion == AuthoringContract.schemaVersion && manifest.atomContractRevision == AuthoringContract.revision && manifest.authoring != nil)
                || ((manifest.schemaVersion == FeatureContract.schemaVersion || isW23SourceSelection || isW24EverydaySource) && manifest.atomContractRevision == FeatureContract.revision && manifest.featureFamily != nil && manifest.authoring != nil)),
              let table = manifest.table else {
            throw ContractError.invalid("Registry has no table selection")
        }
        try table.validate()
        return try .init(registry: identity, environments: table.environments)
    }
    public func tableEnvironment(named name: String) -> TableEnvironment? {
        guard let e = TableEnvironment(rawValue: name), manifest.table?.environments.contains(e) == true else { return nil }
        return e
    }
}
