import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {
    package static func everydaySourceManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource:"e24-everyday-source-v1",withExtension:"json") else { throw ContractError.invalid("Missing selected source") }
        let data = try Data(contentsOf:url)
        guard Digest.hex(Digest.sha256(data)) == SourceContract.registryDigest else { throw ContractError.invalid("Changed selected source bytes") }
        return data
    }
    package static func everydaySource() throws -> Self {
        try .init(identity:SourceContract.sourceRegistry,manifest:JSONDecoder().decode(RegistryManifest.self,from:everydaySourceManifestData()))
    }
    /// The same snapshot, read and verified once per process. Engines that
    /// render many formulas use this instead of rereading the resource.
    package static func everydaySourceShared() throws -> Self { try everydayShared.get() }
    private static let everydayShared = Result { try everydaySource() }
    /// The native owner selections of the shared registry, derived once.
    package static func everydayOwnerSelectionsShared() throws -> EverydayOwnerSelections { try everydaySelections.get() }
    private static let everydaySelections = Result { try EverydayOwnerSelections(everydayShared.get()) }
    package var isEverydaySource:Bool {
        manifest.schemaVersion == SourceContract.schemaVersion && manifest.sourceProfile == SourceContract.sourceProfile
            && manifest.upstreamCommit == SourceContract.katexCommit && identity == (try? SourceContract.sourceRegistry)
    }
    static func validateEverydayManifest(identity:RegistryIdentity,manifest:RegistryManifest) throws {
        guard identity == (try SourceContract.sourceRegistry),manifest.schemaVersion == SourceContract.schemaVersion,
              manifest.w24Practical == EverydaySourceSelection(),
              manifest.sourceProfile == SourceContract.sourceProfile,manifest.upstreamCommit == SourceContract.katexCommit else {
            throw ContractError.invalid("Registry/source/declaration mismatch")
        }
        let canonical = try JSONDecoder().decode(RegistryManifest.self,from:everydaySourceManifestData())
        let e = JSONEncoder();e.outputFormatting = [.sortedKeys]
        guard try e.encode(manifest) == e.encode(canonical) else { throw ContractError.invalid("Registry differs from selected bytes") }
    }
}

/// The selections a native KaTeX font owner is built from.
package struct EverydayOwnerSelections: Sendable {
    package let operatorDelimiter: OperatorDelimiterSelection
    package let table: TableSelection
    package let authoring: AuthoringSelection
    package let feature: FeatureSelection
    package let registry: RegistryIdentity
    init(_ registry: RegistrySnapshot) throws {
        operatorDelimiter = try registry.operatorDelimiterSelection(); table = try registry.tableSelection()
        authoring = try registry.authoringSelection(); feature = try registry.featureSelection()
        self.registry = registry.identity
    }
}
