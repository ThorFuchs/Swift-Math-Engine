import Foundation
import SwiftMathDigest
import SwiftMathModel

package struct FeatureFamilyRegistry: Codable, Hashable, Sendable {
    package let contractRevision: String
    package let tier: FeatureTier
    package let decorations: [DecorationKind]
    package let fractions: [FeatureFractionCommand]
    package func validate(commands: [CommandDeclaration]) throws {
        let expectedDecorations = DecorationKind.allCases.filter { !$0.isExtension && (tier == .stretch || $0.isPrimary) }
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
}
