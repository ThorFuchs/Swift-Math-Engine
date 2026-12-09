import Foundation
import SwiftMathDigest
import SwiftMathModel

/// Explicit new source selection. Shared-data admission is not a native execution card.
extension RegistrySnapshot {
    package static func tablesPrimary() throws -> Self {
        let data = try tablesPrimaryManifestData(), identity = try tablesPrimaryIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("W13 table registry bytes changed")
        }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var tablesPrimaryIdentity: RegistryIdentity {
        get throws { try .init(revision: "E13.tables-primary.v1", digest: SHA256Digest("ca4eaeab075c62b1052d489846687b00875001950a54b4f6b81d5b4a7c6d6095")) }
    }
    package static func tablesPrimaryManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e13-tables-primary-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing explicit W13 table registry")
        }
        return try Data(contentsOf: url)
    }
    /// Separate W13 stretch selection; old primary bytes/default helpers remain frozen.
    package static func tablesStretch() throws -> Self {
        let data = try tablesStretchManifestData(), identity = try tablesStretchIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("W13 stretch table registry bytes changed")
        }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var tablesStretchIdentity: RegistryIdentity {
        get throws { try .init(revision: "E13.tables-stretch.v1", digest: SHA256Digest("76e19710ba23b5d9679bc77415f4763b2cd603e1b2815376a5a58fd72ea2dbb4")) }
    }
    package static func tablesStretchManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e13-tables-stretch-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing explicit W13 stretch table registry")
        }
        return try Data(contentsOf: url)
    }

}
