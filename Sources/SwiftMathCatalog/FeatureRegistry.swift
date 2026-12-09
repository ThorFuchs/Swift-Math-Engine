import Foundation
import SwiftMathDigest
import SwiftMathModel

package struct FeatureFamilyRegistry: Codable, Hashable, Sendable {
    package let contractRevision: String
    package let tier: FeatureTier
    package let decorations: [DecorationKind]
    package let fractions: [FeatureFractionCommand]
    package func validate(commands: [CommandDeclaration]) throws {
        let expectedDecorations = DecorationKind.allCases.filter { tier == .stretch || $0.isPrimary }
        let expectedFractions = FeatureFractionCommand.allCases.filter { tier == .stretch || $0.isPrimary }
        guard contractRevision == FeatureContract.revision,
              decorations.count == expectedDecorations.count, Set(decorations) == Set(expectedDecorations),
              fractions.count == expectedFractions.count, Set(fractions) == Set(expectedFractions) else {
            throw ContractError.invalid("Unknown finite W16 feature selection")
        }
        let selected = commands.filter { $0.recipe == .decoration || $0.recipe == .generalizedFraction }
        guard Set(selected.map(\.spelling)) == Set(decorations.map(\.command) + fractions.map(\.command)) else {
            throw ContractError.invalid("Feature registry commands differ from selected finite semantics")
        }
        for command in selected {
            let decoration = decorations.first { $0.command == command.spelling }
            guard command.recipe == (decoration == nil ? .generalizedFraction : .decoration),
                  command.requiredMathArguments == (decoration != nil ? 1 : command.spelling == "\\genfrac" ? 6
                    : ["\\over", "\\choose", "\\atop", "\\brace", "\\brack", "\\above"].contains(command.spelling) ? 0 : 2),
                  command.optionalMathArguments == 0 else { throw ContractError.invalid("Finite feature argument contract mismatch") }
        }
    }
}

extension RegistrySnapshot {
    package func featureSelection() throws -> FeatureSelection {
        guard (manifest.schemaVersion == FeatureContract.schemaVersion || isW23SourceSelection || isW24EverydaySource),
              manifest.atomContractRevision == FeatureContract.revision, let family = manifest.featureFamily else {
            throw ContractError.invalid("Registry has no W16 feature selection")
        }
        try family.validate(commands: manifest.commands)
        return .init(registry: identity, tier: family.tier)
    }
    package static func featuresPrimary() throws -> Self { try features(tier: .primary) }
    package static func featuresStretch() throws -> Self { try features(tier: .stretch) }
    /// Additive selection; the original primary registry/helper remains frozen.
    package static func featuresPrimaryDotless() throws -> Self {
        let data = try featuresPrimaryDotlessManifestData(), identity = try featuresPrimaryDotlessIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("W16 dotless registry bytes changed")
        }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var featuresPrimaryDotlessIdentity: RegistryIdentity {
        get throws { try .init(revision: "E16.features-primary-dotless.v1",
            digest: SHA256Digest("cebd4fe1d6a8631ac0daa31597683a6358f765cf4f0a4e0d98d24bb7ef0e19f2")) }
    }
    package static func featuresPrimaryDotlessManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e16-features-primary-dotless-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing explicit W16 dotless registry")
        }
        return try Data(contentsOf: url)
    }
    /// W18 explicit selection; old primary/stretch/dotless helpers are immutable.
    /// Registry declarations do not establish compiler or native availability.
    package static func featuresStretchDotless() throws -> Self {
        let data = try featuresStretchDotlessManifestData(), identity = try featuresStretchDotlessIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("W18 stretch-dotless registry bytes changed")
        }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var featuresStretchDotlessIdentity: RegistryIdentity {
        get throws { try .init(revision: "E18.features-stretch-dotless.v1", digest: SHA256Digest("913ddb25ef9441ee2ff35d200cc9e38e186009f4b8a14ea81664d0c8da7d41cc")) }
    }
    package static func featuresStretchDotlessManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e18-features-stretch-dotless-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing W18 stretch-dotless registry")
        }
        return try Data(contentsOf: url)
    }
    /// W18 explicit selection; old primary/stretch/dotless helpers are immutable.
    /// Registry declarations do not establish compiler or native availability.
    package static func featuresStretchDotlessV2() throws -> Self {
        let data = try featuresStretchDotlessV2ManifestData(), identity = try featuresStretchDotlessV2Identity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("W18 stretch-dotless registry bytes changed")
        }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var featuresStretchDotlessV2Identity: RegistryIdentity {
        get throws { try .init(revision: "E18.features-stretch-dotless.v2", digest: SHA256Digest("8db1330b7a9ac43646ee44815e1ea59df0a90c2fe65d3630ed01de55156e40cb")) }
    }
    package static func featuresStretchDotlessV2ManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e18-features-stretch-dotless-v2", withExtension: "json") else {
            throw ContractError.invalid("Missing W18 stretch-dotless registry")
        }
        return try Data(contentsOf: url)
    }
    /// W18 explicit selection; old primary/stretch/dotless helpers are immutable.
    /// Registry declarations do not establish compiler or native availability.
    package static func featuresDisplayDotless() throws -> Self {
        let data = try featuresDisplayDotlessManifestData(), identity = try featuresDisplayDotlessIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("W18 display-dotless registry bytes changed")
        }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var featuresDisplayDotlessIdentity: RegistryIdentity {
        get throws { try .init(revision: "E18.features-display-dotless.v1", digest: SHA256Digest("f838c82d6e7e2e924f7c2999842649f0ff8e080ac16fc8cbcabcfc18e9a511b6")) }
    }
    package static func featuresDisplayDotlessManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e18-features-display-dotless-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing W18 display-dotless registry")
        }
        return try Data(contentsOf: url)
    }
    /// W18 explicit selection; old primary/stretch/dotless helpers are immutable.
    /// Registry declarations do not establish compiler or native availability.
    package static func featuresDisplayDotlessV2() throws -> Self {
        let data = try featuresDisplayDotlessV2ManifestData(), identity = try featuresDisplayDotlessV2Identity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("W18 display-dotless registry bytes changed")
        }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var featuresDisplayDotlessV2Identity: RegistryIdentity {
        get throws { try .init(revision: "E18.features-display-dotless.v2", digest: SHA256Digest("e727e3e79122373e1daedef5bb9d2d692b6dd5b096d7de9a1a1d602d51ee064a")) }
    }
    package static func featuresDisplayDotlessV2ManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e18-features-display-dotless-v2", withExtension: "json") else {
            throw ContractError.invalid("Missing W18 display-dotless registry")
        }
        return try Data(contentsOf: url)
    }
    private static func features(tier: FeatureTier) throws -> Self {
        let data = try featureManifestData(tier: tier), identity = try featureIdentity(tier: tier)
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("W16 registry bytes changed")
        }
        return try .init(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var featuresPrimaryIdentity: RegistryIdentity { get throws { try featureIdentity(tier: .primary) } }
    package static var featuresStretchIdentity: RegistryIdentity { get throws { try featureIdentity(tier: .stretch) } }
    package static func featureIdentity(tier: FeatureTier) throws -> RegistryIdentity {
        try .init(revision: "E16.features-" + tier.rawValue + ".v1", digest: SHA256Digest(
            tier == .primary ? "e80c9efe98db136298512a12597e6cb04a233af93817ddf8565750317a12b363" : "36b3a57e2f8cd4770533e283622bb718a88206dc486d586ffcbdbea07f1a8200"))
    }
    package static func featureManifestData(tier: FeatureTier) throws -> Data {
        guard let url = Bundle.module.url(forResource: "e16-features-" + tier.rawValue + "-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing explicit W16 feature registry")
        }
        return try Data(contentsOf: url)
    }
}
