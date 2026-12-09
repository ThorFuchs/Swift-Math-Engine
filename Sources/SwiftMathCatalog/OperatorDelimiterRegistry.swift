import Foundation
import SwiftMathModel

package struct OperatorDelimiterRegistry: Codable, Hashable, Sendable {
    package let operatorIDs: [String]
    package let delimiterIDs: [String]
    package let fixedCommands: [String]
    package let glyphRecipeIDs: [String]
    package func selection(registry: RegistryIdentity, fontStyle: FontStyleSelection) throws -> OperatorDelimiterSelection {
        try .init(registry: registry, fontStyle: fontStyle, operatorIDs: operatorIDs,
            delimiterIDs: delimiterIDs, fixedCommands: fixedCommands, glyphRecipeIDs: glyphRecipeIDs)
    }
}
extension RegistrySnapshot {
    package func operatorDelimiterSelection() throws -> OperatorDelimiterSelection {
        guard (manifest.schemaVersion == OperatorDelimiterContract.schemaVersion && manifest.atomContractRevision == OperatorDelimiterContract.revision)
                || (manifest.schemaVersion == TableContract.schemaVersion && manifest.atomContractRevision == TableContract.revision && manifest.table != nil)
                || (manifest.schemaVersion == AuthoringContract.schemaVersion && manifest.atomContractRevision == AuthoringContract.revision && manifest.table != nil && manifest.authoring != nil)
                || ((manifest.schemaVersion == FeatureContract.schemaVersion || isW23SourceSelection || isW24EverydaySource) && manifest.atomContractRevision == FeatureContract.revision && manifest.featureFamily != nil && manifest.table != nil && manifest.authoring != nil) else {
            throw ContractError.invalid("Registry has no operator/delimiter selection")
        }
        guard
              let declarations = manifest.operatorDelimiter else { throw ContractError.invalid("Registry has no operator/delimiter selection") }
        return try declarations.selection(registry: identity, fontStyle: fontStyleSelection())
    }
    package func operatorDefinition(for input: String) -> OperatorDefinition? {
        guard manifest.operatorDelimiter?.operatorIDs.contains(input) == true else { return nil }
        return OperatorDelimiterContract.operatorDefinition(id: input)
    }
    package func delimiterDefinition(for input: String) -> DelimiterDefinition? {
        guard manifest.operatorDelimiter?.delimiterIDs.contains(input) == true else { return nil }
        return OperatorDelimiterContract.delimiterDefinition(id: input)
    }
    package func fixedDelimiterCommand(for input: String) -> FixedDelimiterCommand? {
        guard manifest.operatorDelimiter?.fixedCommands.contains(input) == true else { return nil }
        return OperatorDelimiterContract.fixedCommand(input)
    }
    package func operatorNameGlyph(sourceText: String, normalizedText: String, face: KaTeXFontFace) -> OperatorGlyphRecipe? {
        guard let recipe = OperatorDelimiterContract.nameGlyph(key: .init(sourceText: sourceText, normalizedText: normalizedText, face: face)),
              manifest.operatorDelimiter?.glyphRecipeIDs.contains(recipe.id) == true else { return nil }
        return recipe
    }
}
