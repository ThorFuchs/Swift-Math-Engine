import Foundation
import SwiftMathDigest
import SwiftMathModel

/// Explicit W10 selectors. Calling these does not choose a global/default context;
/// native admission requires the matching actual E card/composition and C profile.
extension RegistrySnapshot {
    package static func operatorsAndFunctions() throws -> Self {
        let data = try operatorsAndFunctionsManifestData(), identity = try operatorsAndFunctionsIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("W10 selected registry bytes changed")
        }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var operatorsAndFunctionsIdentity: RegistryIdentity {
        get throws { try .init(revision: "E10.operators-functions.v1", digest: SHA256Digest("8c655283b67e9f8e1e52e939b0815f22e23cf5a6f8ac6cdc2ce098db6598fd59")) }
    }
    package static func operatorsAndFunctionsManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e10-operators-functions-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing explicit W10 registry")
        }
        return try Data(contentsOf: url)
    }
    package static func operatorsAndDelimiters() throws -> Self {
        let data = try operatorsAndDelimitersManifestData(), identity = try operatorsAndDelimitersIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("W10 selected registry bytes changed")
        }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var operatorsAndDelimitersIdentity: RegistryIdentity {
        get throws { try .init(revision: "E10.operators-delimiters.v1", digest: SHA256Digest("53d37d78be3be138bc3710e928828a7fb3be89a3e6ccb6a270ecf73d8d194e2f")) }
    }
    package static func operatorsAndDelimitersManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e10-operators-delimiters-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing explicit W10 registry")
        }
        return try Data(contentsOf: url)
    }
}
