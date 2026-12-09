import Foundation
import SwiftMathDigest
import SwiftMathModel

extension RegistrySnapshot {
    package static func w24EverydaySourceManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource:"e24-everyday-source-v1",withExtension:"json") else { throw ContractError.invalid("Missing W24 selected source") }
        let data = try Data(contentsOf:url)
        guard Digest.hex(Digest.sha256(data)) == W24Contract.registryDigest else { throw ContractError.invalid("Changed W24 selected source bytes") }
        return data
    }
    package static func w24EverydaySource() throws -> Self {
        try .init(identity:W24Contract.sourceRegistry,manifest:JSONDecoder().decode(RegistryManifest.self,from:w24EverydaySourceManifestData()))
    }
    /// The same snapshot, read and verified once per process. Engines that
    /// render many formulas use this instead of rereading the resource.
    package static func w24EverydaySourceShared() throws -> Self { try w24Shared.get() }
    private static let w24Shared = Result { try w24EverydaySource() }
    package var isW24EverydaySource:Bool {
        manifest.schemaVersion == W24Contract.schemaVersion && manifest.sourceProfile == W24Contract.sourceProfile
            && manifest.upstreamCommit == W24Contract.katexCommit && identity == (try? W24Contract.sourceRegistry)
    }
    static func validateW24Manifest(identity:RegistryIdentity,manifest:RegistryManifest) throws {
        guard identity == (try W24Contract.sourceRegistry),manifest.schemaVersion == W24Contract.schemaVersion,
              manifest.w24Practical == W24SourceSelection(),manifest.rawDataPilot == nil,
              manifest.sourceProfile == W24Contract.sourceProfile,manifest.upstreamCommit == W24Contract.katexCommit else {
            throw ContractError.invalid("W24 registry/source/declaration mismatch")
        }
        let canonical = try JSONDecoder().decode(RegistryManifest.self,from:w24EverydaySourceManifestData())
        let e = JSONEncoder();e.outputFormatting = [.sortedKeys]
        guard try e.encode(manifest) == e.encode(canonical) else { throw ContractError.invalid("W24 registry differs from selected bytes") }
    }
}
