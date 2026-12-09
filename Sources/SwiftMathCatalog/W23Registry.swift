import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {
    /// An opt-in source selection, not a capability or a parity admission.
    package static func w23CommonSource() throws -> Self {
        let data = try w23CommonSourceManifestData()
        return try .init(identity: W23Contract.sourceRegistry,
            manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }

    package static func w23CommonSourceManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e23-common-source-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing W23 common source registry")
        }
        let data = try Data(contentsOf: url)
        guard Digest.hex(Digest.sha256(data)) == W23Contract.registryDigest else {
            throw ContractError.invalid("W23 common source registry bytes changed")
        }
        return data
    }

    package var isW23CommonSource: Bool {
        manifest.schemaVersion == W23Contract.schemaVersion
            && manifest.sourceProfile == W23Contract.sourceProfile
            && manifest.upstreamCommit == W23Contract.katexCommit
            && identity.revision == W23Contract.registryRevision
            && identity.digest.hex == W23Contract.registryDigest
    }

    package var isW23RawDataLiteral: Bool {
        manifest.schemaVersion == RawDataContract.registrySchemaVersion
            && manifest.sourceProfile == RawDataContract.sourceProfile
            && manifest.upstreamCommit == W23Contract.katexCommit
            && identity.revision == RawDataContract.registryRevision
            && identity.digest.hex == RawDataContract.registrySHA256
    }
    package var isW23SourceSelection: Bool { isW23CommonSource || isW23RawDataLiteral }
    package static func w23RawDataLiteral() throws -> Self {
        let data = try w23RawDataLiteralManifestData()
        return try .init(identity: RawDataContract.sourceRegistry,
            manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static func w23RawDataLiteralManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e23-html-data-literal-v1", withExtension: "json") else {
            throw ContractError.invalid("Missing W23 literal raw data registry")
        }
        let data = try Data(contentsOf: url)
        guard Digest.hex(Digest.sha256(data)) == RawDataContract.registrySHA256 else {
            throw ContractError.invalid("W23 literal raw data registry bytes changed")
        }
        return data
    }

    /// Public construction cannot stamp a changed selection with the frozen identity.
    /// Comparing sorted encoded data also preserves byte distinctions in Unicode text
    /// that Swift String equality alone may treat as canonically equivalent.
    static func validateW23Manifest(identity: RegistryIdentity, manifest: RegistryManifest) throws {
        let raw = manifest.schemaVersion == RawDataContract.registrySchemaVersion
        let expectedIdentity = try raw ? RawDataContract.sourceRegistry : W23Contract.sourceRegistry
        guard identity == expectedIdentity,
              manifest.schemaVersion == (raw ? RawDataContract.registrySchemaVersion : W23Contract.schemaVersion),
              manifest.sourceProfile == (raw ? RawDataContract.sourceProfile : W23Contract.sourceProfile),
              manifest.rawDataPilot == (raw ? RawDataContract.declaration : nil),
              manifest.upstreamCommit == W23Contract.katexCommit else {
            throw ContractError.invalid("W23 source/profile/registry identity mismatch")
        }
        let canonicalData = try raw ? w23RawDataLiteralManifestData() : w23CommonSourceManifestData()
        let canonical = try JSONDecoder().decode(RegistryManifest.self, from: canonicalData)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard try encoder.encode(manifest) == encoder.encode(canonical) else {
            throw ContractError.invalid("W23 registry contents differ from exact selected manifest")
        }
    }
}
