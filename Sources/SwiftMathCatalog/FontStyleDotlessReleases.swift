import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {
    /// Explicit refined selection; original F1 v3 factory and bytes remain frozen.
    package static func fontsF1Dotless() throws -> Self {
        let data = try fontsF1DotlessManifestData(), identity = try fontsF1DotlessIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else { throw ContractError.invalid("Refined font registry bytes mismatch") }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var fontsF1DotlessIdentity: RegistryIdentity {
        get throws { try .init(revision: "E09.fonts-f1-dotless.v1", digest: SHA256Digest("56e04a7c7540c7b8bd12a6f7560c1eb4ee0abe28a0f8e36ccd667c3a97d804d1")) }
    }
    package static func fontsF1DotlessManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e09-fonts-f1-dotless", withExtension: "json") else { throw ContractError.invalid("Missing refined font registry") }
        return try Data(contentsOf: url)
    }
    /// Explicit refined selection; original F2 v3 factory and bytes remain frozen.
    package static func fontsF2Dotless() throws -> Self {
        let data = try fontsF2DotlessManifestData(), identity = try fontsF2DotlessIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else { throw ContractError.invalid("Refined font registry bytes mismatch") }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var fontsF2DotlessIdentity: RegistryIdentity {
        get throws { try .init(revision: "E09.fonts-f2-dotless.v1", digest: SHA256Digest("5057d7da1e06523d6e88060c05a14efa2f68fecfa319e20c1af8de12d5dfcb6f")) }
    }
    package static func fontsF2DotlessManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e09-fonts-f2-dotless", withExtension: "json") else { throw ContractError.invalid("Missing refined font registry") }
        return try Data(contentsOf: url)
    }
}
