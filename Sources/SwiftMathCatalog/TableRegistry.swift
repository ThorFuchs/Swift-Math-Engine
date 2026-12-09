import Foundation
import SwiftMathModel

package struct TableRegistry: Codable, Hashable, Sendable {
    package let contractRevision: String
    package let environments: [TableEnvironment]
    package let evidencePath: String
    package let evidenceBlobSHA: String
    package func validate() throws {
        guard contractRevision == TableContract.revision, !environments.isEmpty,
              Set(environments).count == environments.count,
              evidencePath == "src/environments/array.ts",
              evidenceBlobSHA == "1808d45892337e9c8ce4c5beab8348078d81bad8" else {
            throw ContractError.invalid("Unknown finite table contract/source selection")
        }
    }
}

extension RegistrySnapshot {
    package func tableSelection() throws -> TableSelection {
        guard ((manifest.schemaVersion == TableContract.schemaVersion && manifest.atomContractRevision == TableContract.revision)
                || (manifest.schemaVersion == AuthoringContract.schemaVersion && manifest.atomContractRevision == AuthoringContract.revision && manifest.authoring != nil)
                || ((manifest.schemaVersion == FeatureContract.schemaVersion || isW23SourceSelection || isW24EverydaySource) && manifest.atomContractRevision == FeatureContract.revision && manifest.featureFamily != nil && manifest.authoring != nil)),
              let table = manifest.table else {
            throw ContractError.invalid("Registry has no table selection")
        }
        try table.validate()
        return try .init(registry: identity, environments: table.environments)
    }
    package func tableEnvironment(named name: String) -> TableEnvironment? {
        guard let e = TableEnvironment(rawValue: name), manifest.table?.environments.contains(e) == true else { return nil }
        return e
    }
}
