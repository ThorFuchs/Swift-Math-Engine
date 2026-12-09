import Foundation
import SwiftMathModel

package struct AuthoringRegistry: Codable, Hashable, Sendable {
    package let contractRevision: String
    package let tier: AuthoringTier
    package let spaceInputs: [String]
    package func validate() throws {
        let expected = AuthoringContract.positiveSpaceInputs + (tier == .stretch ? AuthoringContract.negativeSpaceInputs : [])
        guard contractRevision == AuthoringContract.revision, spaceInputs.count == expected.count,
              Set(spaceInputs) == Set(expected) else { throw ContractError.invalid("Unknown finite authoring selection") }
    }
}
extension RegistrySnapshot {
    package func authoringSelection() throws -> AuthoringSelection {
        guard ((manifest.schemaVersion == AuthoringContract.schemaVersion && manifest.atomContractRevision == AuthoringContract.revision)
                || ((manifest.schemaVersion == FeatureContract.schemaVersion || isW23SourceSelection || isW24EverydaySource) && manifest.atomContractRevision == FeatureContract.revision && manifest.featureFamily != nil)),
              let authoring = manifest.authoring else { throw ContractError.invalid("Registry has no authoring selection") }
        try authoring.validate()
        return .init(registry: identity, tier: authoring.tier)
    }
    package func explicitSpace(for input: String) -> ExplicitSpaceIntent? {
        guard manifest.authoring?.spaceInputs.contains(input) == true else { return nil }
        return AuthoringContract.space(for: input)
    }
}
