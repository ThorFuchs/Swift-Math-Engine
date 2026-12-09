import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {
    /// Explicit W14 primary source selection; never a native execution/admission card.
    package static func authoringPrimary() throws -> Self {
        let data = try authoringPrimaryManifestData(), identity = try authoringPrimaryIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("W14 primary authoring registry bytes changed")
        }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var authoringPrimaryIdentity: RegistryIdentity {
        get throws { try .init(revision: "E14.authoring-primary.v1", digest: SHA256Digest("4d2fc525df96125b79a0e26985c965deeea4cb79dee7aefa17e2137551eb7fcb")) }
    }
    package static func authoringPrimaryManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e14-authoring-primary-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing explicit W14 primary authoring registry")
        }
        return try Data(contentsOf: url)
    }
}

extension RegistrySnapshot {
    /// Explicit W14 stretch source selection; never a native execution/admission card.
    package static func authoringStretch() throws -> Self {
        let data = try authoringStretchManifestData(), identity = try authoringStretchIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("W14 stretch authoring registry bytes changed")
        }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var authoringStretchIdentity: RegistryIdentity {
        get throws { try .init(revision: "E14.authoring-stretch.v1", digest: SHA256Digest("327393461765387aba5b49499b5b38b8c6a6a3caf91cf2cf4a1953bbd2e39231")) }
    }
    package static func authoringStretchManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e14-authoring-stretch-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing explicit W14 stretch authoring registry")
        }
        return try Data(contentsOf: url)
    }
}
