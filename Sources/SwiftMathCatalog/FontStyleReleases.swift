import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {
    /// Explicit E09 data context. Native capability requires its actual producer/profile/card.
    package static func fontsF1() throws -> Self {
        let data = try fontsF1ManifestData(), identity = try fontsF1Identity
        let hash = Digest.hex(Digest.sha256(data))
        guard hash == identity.digest.hex else { throw ContractError.invalid("FontsF1 registry bytes mismatch") }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var fontsF1Identity: RegistryIdentity {
        get throws { try .init(revision: "E09.fonts-f1.v3", digest: SHA256Digest("254fe72674f7008c06ac8e84a9b7c31f0824c97a7eb0a151552d5f15c90e35f7")) }
    }
    package static func fontsF1ManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e09-fonts-f1", withExtension: "json") else { throw ContractError.invalid("Missing FontsF1 registry") }
        return try Data(contentsOf: url)
    }
    /// Explicit E09 data context. Native capability requires its actual producer/profile/card.
    package static func fontsF2() throws -> Self {
        let data = try fontsF2ManifestData(), identity = try fontsF2Identity
        let hash = Digest.hex(Digest.sha256(data))
        guard hash == identity.digest.hex else { throw ContractError.invalid("FontsF2 registry bytes mismatch") }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var fontsF2Identity: RegistryIdentity {
        get throws { try .init(revision: "E09.fonts-f2.v3", digest: SHA256Digest("0af3cf8e10945f56fa296352d14403987b0cd5ad2833e653f74738f10ccb6c6a")) }
    }
    package static func fontsF2ManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e09-fonts-f2", withExtension: "json") else { throw ContractError.invalid("Missing FontsF2 registry") }
        return try Data(contentsOf: url)
    }
}
