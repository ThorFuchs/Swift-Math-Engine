import Foundation
import SwiftMathModel

package enum FontArgumentKind: String, Codable, Hashable, Sendable { case scanned, remainder }
package struct FontCommandDeclaration: Codable, Hashable, Sendable {
    package let spelling: String
    package let alphabet: MathAlphabet
    package let argumentKind: FontArgumentKind
    package let allowedInPrimitiveArgument: Bool
    package let evidencePath: String
    package let evidenceBlobSHA: String
    package init(spelling: String, alphabet: MathAlphabet, argumentKind: FontArgumentKind = .scanned,
                allowedInPrimitiveArgument: Bool, evidencePath: String = "src/functions/font.ts",
                evidenceBlobSHA: String = "49949b0ffc77618b1b44a0c39d7a8e7f2d700f97") {
        self.spelling = spelling; self.alphabet = alphabet; self.argumentKind = argumentKind
        self.allowedInPrimitiveArgument = allowedInPrimitiveArgument
        self.evidencePath = evidencePath; self.evidenceBlobSHA = evidenceBlobSHA
    }
}
package struct MathStyleCommandDeclaration: Codable, Hashable, Sendable {
    package let spelling: String
    package let style: MathStyle
    package let evidencePath: String
    package let evidenceBlobSHA: String
    package init(spelling: String, style: MathStyle, evidencePath: String = "src/functions/styling.ts",
                evidenceBlobSHA: String = "858e58222d00456ec21f18aad8ba8b4b149cdbd8") {
        self.spelling = spelling; self.style = style; self.evidencePath = evidencePath; self.evidenceBlobSHA = evidenceBlobSHA
    }
}
package struct FontStyleRegistry: Codable, Hashable, Sendable {
    package let commands: [FontCommandDeclaration]
    package let styles: [MathStyleCommandDeclaration]
    package let recipeIDs: [String]
    package let builtinNames: [String]
    package init(commands: [FontCommandDeclaration], styles: [MathStyleCommandDeclaration], recipeIDs: [String], builtinNames: [String]) {
        self.commands = commands; self.styles = styles; self.recipeIDs = recipeIDs; self.builtinNames = builtinNames
    }
    package func validate() throws {
        guard Set(commands.map(\.spelling)).count == commands.count, Set(styles.map(\.spelling)).count == styles.count,
              Set(recipeIDs).count == recipeIDs.count, Set(builtinNames).count == builtinNames.count,
              commands.allSatisfy({ Self.fontCommands.contains($0) }), styles.allSatisfy({ Self.styleCommands.contains($0) }),
              builtinNames.allSatisfy({ FontBuiltinDefinition.names.contains($0) }),
              recipeIDs.allSatisfy({ FontStyleContract.recipe(id: $0) != nil }) else {
            throw ContractError.invalid("Unknown or duplicate finite font/style declaration or recipe")
        }
        try FontStyleContract.validateResolutionKeys(recipeIDs: recipeIDs)
    }
    package static let fontCommands: [FontCommandDeclaration] = [
        ("\\mathrm", MathAlphabet.roman), ("\\mathit", .textItalic), ("\\mathbf", .bold), ("\\mathnormal", .normal),
        ("\\mathsfit", .sansItalic), ("\\mathbb", .doubleStruck), ("\\mathcal", .calligraphic), ("\\mathfrak", .fraktur),
        ("\\mathscr", .script), ("\\mathsf", .sans), ("\\mathtt", .typewriter), ("\\boldsymbol", .boldSymbol),
        ("\\Bbb", .doubleStruck), ("\\bold", .bold), ("\\frak", .fraktur), ("\\bm", .boldSymbol)
    ].map { .init(spelling: $0.0, alphabet: $0.1, allowedInPrimitiveArgument: $0.1 != .boldSymbol) }
    package static let styleCommands: [MathStyleCommandDeclaration] = [
        .init(spelling: "\\displaystyle", style: .display), .init(spelling: "\\textstyle", style: .text),
        .init(spelling: "\\scriptstyle", style: .script), .init(spelling: "\\scriptscriptstyle", style: .scriptScript)
    ]
}

extension RegistrySnapshot {
    package func fontStyleSelection() throws -> FontStyleSelection {
        guard let style = manifest.fontStyle else { throw ContractError.invalid("Registry has no font/style selection") }
        return try .init(registry: identity, recipeIDs: style.recipeIDs)
    }
    package func fontCommand(for spelling: String) -> FontCommandDeclaration? {
        manifest.fontStyle?.commands.first { $0.spelling.utf8.elementsEqual(spelling.utf8) }
    }
    package func styleCommand(for spelling: String) -> MathStyleCommandDeclaration? {
        manifest.fontStyle?.styles.first { $0.spelling.utf8.elementsEqual(spelling.utf8) }
    }
    package func fontRecipe(id: String) -> FontAtomRecipe? {
        guard manifest.fontStyle?.recipeIDs.contains(id) == true else { return nil }
        return FontStyleContract.recipe(id: id)
    }
    package func fontRecipe(source: FontSourceAtom, requestedAlphabet: MathAlphabet?) -> FontAtomRecipe? {
        let values = FontStyleContract.recipes(source: source, requestedAlphabet: requestedAlphabet)
            .filter { manifest.fontStyle?.recipeIDs.contains($0.id) == true }
        return values.count == 1 ? values.first : nil
    }
}
