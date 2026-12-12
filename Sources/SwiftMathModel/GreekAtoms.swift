import Foundation

/// Explicit physical intent under W07.GREEK.v1. Core semantics use MathVariant.
package enum KaTeXAtomFace: String, Codable, Hashable, Sendable {
    case mainRegular = "Main-Regular", mathItalic = "Math-Italic"
    case amsRegular = "AMS-Regular", mainItalic = "Main-Italic"

    package func admits(text: String, role: AtomRole, atomClass: AtomClass, variant: MathVariant) -> Bool {
        guard role == .identifier, atomClass == .ordinary, text.unicodeScalars.count == 1,
              let scalar = text.unicodeScalars.first?.value else { return false }
        let capitals = "ΓΔΘΛΞΠΣΥΦΨΩ"
        func containsScalar(_ values: String) -> Bool { values.unicodeScalars.contains { $0.value == scalar } }
        switch self {
        case .mainRegular: return variant == .normal && (containsScalar(capitals) || (65...90).contains(scalar))
        case .mathItalic: return variant == .italic && containsScalar("αβγδϵζηθικλμνξοπρστυϕχψωεϑϖϱςφ")
        case .amsRegular: return variant == .normal && containsScalar("ϝϰ")
        case .mainItalic: return variant == .italic && containsScalar(capitals)
        }
    }
}

package enum GreekAtomContract {
    package static let revision = "W07.GREEK.v1"
    package static let schemaVersion = 2
}

package enum BuiltinAliasRecipe: String, Codable, Hashable, Sendable {
    case mathItalicCapital, uprightCapital, symbolAlias, dualOutputDotless
}

/// Closed, pinned definitions; this is not an author macro table or a parser.
/// Codable validates every field against the immutable finite contract.
package struct PinnedBuiltinDefinition: Codable, Hashable, Sendable {
    package let macroName: String
    package let path: String
    package let blobSHA: String
    package let line: Int
    package let replacement: SourceDocument
    package let recipe: BuiltinAliasRecipe
    package let target: String
    package let text: String
    package let variant: MathVariant
    package let compatibilityFace: KaTeXAtomFace
    /// Only the separately selected W16 dotless aliases have a logical branch.
    /// Historical definitions omit this field and retain their encoded identity.
    package let coreText: String?

    package init(macroName: String) throws {
        guard let value = Self.definitions[macroName] else { throw ContractError.invalid("Unknown pinned built-in alias") }
        self.macroName = macroName; path = "src/macros.ts"
        blobSHA = "02532b2d49256c9c55a5c9ad88c2d0735ee1b58f"
        line = value.line; target = value.target; text = value.text; recipe = value.recipe
        coreText = recipe == .dualOutputDotless ? (macroName == "\\imath" ? "\u{0131}" : "\u{0237}") : nil
        let expansion: String
        switch recipe {
        case .mathItalicCapital:
            variant = .italic; compatibilityFace = .mainItalic; expansion = "\\mathit{" + target + "}"
        case .uprightCapital:
            variant = .normal; compatibilityFace = .mainRegular; expansion = "\\mathrm{" + target + "}"
        case .symbolAlias:
            variant = .italic; compatibilityFace = .mathItalic; expansion = target
        case .dualOutputDotless:
            variant = .italic; compatibilityFace = .mathItalic
            expansion = "\\html@mathml{" + target + "}{" + (coreText ?? "") + "}"
        }
        replacement = .init(key: .init(documentID: "katex:" + EngineContract.katexCommit + ":src/macros.ts:" + macroName, revision: 1),
                            text: expansion, profile: .katex019)
    }
    package var definitionSpan: SourceSpan {
        .init(source: replacement.key, start: 0, end: replacement.text.utf8.count)
    }
    package func validate() throws {
        let expected = try Self(macroName: macroName)
        guard self == expected, text.utf8.elementsEqual(expected.text.utf8) else { throw ContractError.invalid("Pinned built-in definition mismatch") }
    }
    private enum CodingKeys: String, CodingKey {
        case macroName, path, blobSHA, line, replacement, recipe, target, text, variant, compatibilityFace, coreText
    }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        macroName = try c.decode(String.self, forKey: .macroName); path = try c.decode(String.self, forKey: .path)
        blobSHA = try c.decode(String.self, forKey: .blobSHA); line = try c.decode(Int.self, forKey: .line)
        replacement = try c.decode(SourceDocument.self, forKey: .replacement)
        recipe = try c.decode(BuiltinAliasRecipe.self, forKey: .recipe); target = try c.decode(String.self, forKey: .target)
        text = try c.decode(String.self, forKey: .text); variant = try c.decode(MathVariant.self, forKey: .variant)
        compatibilityFace = try c.decode(KaTeXAtomFace.self, forKey: .compatibilityFace)
        coreText = try c.decodeIfPresent(String.self, forKey: .coreText)
        try validate()
    }
    package static var names: [String] { definitions.keys.filter { !featureDotlessNames.contains($0) }.sorted() }
    package static let featureDotlessNames = ["\\imath", "\\jmath"]
    private static let definitions: [String: (target: String, text: String, recipe: BuiltinAliasRecipe, line: Int)] = [
        "\\varGamma": ("\\Gamma", "Γ", .mathItalicCapital, 357),
        "\\varDelta": ("\\Delta", "Δ", .mathItalicCapital, 358),
        "\\varTheta": ("\\Theta", "Θ", .mathItalicCapital, 359),
        "\\varLambda": ("\\Lambda", "Λ", .mathItalicCapital, 360),
        "\\varXi": ("\\Xi", "Ξ", .mathItalicCapital, 361),
        "\\varPi": ("\\Pi", "Π", .mathItalicCapital, 362),
        "\\varSigma": ("\\Sigma", "Σ", .mathItalicCapital, 363),
        "\\varUpsilon": ("\\Upsilon", "Υ", .mathItalicCapital, 364),
        "\\varPhi": ("\\Phi", "Φ", .mathItalicCapital, 365),
        "\\varPsi": ("\\Psi", "Ψ", .mathItalicCapital, 366),
        "\\varOmega": ("\\Omega", "Ω", .mathItalicCapital, 367),
        "\\Alpha": ("A", "A", .uprightCapital, 856),
        "\\Beta": ("B", "B", .uprightCapital, 857),
        "\\Chi": ("X", "X", .uprightCapital, 859),
        "\\Epsilon": ("E", "E", .uprightCapital, 866),
        "\\Eta": ("H", "H", .uprightCapital, 867),
        "\\Iota": ("I", "I", .uprightCapital, 875),
        "\\Kappa": ("K", "K", .uprightCapital, 877),
        "\\Mu": ("M", "M", .uprightCapital, 884),
        "\\Nu": ("N", "N", .uprightCapital, 886),
        "\\Omicron": ("O", "O", .uprightCapital, 887),
        "\\Rho": ("P", "P", .uprightCapital, 895),
        "\\Tau": ("T", "T", .uprightCapital, 902),
        "\\Zeta": ("Z", "Z", .uprightCapital, 906),
        "\\thetasym": ("\\vartheta", "ϑ", .symbolAlias, 903),
        "\\imath": ("\\@imath", "\u{e131}", .dualOutputDotless, 788),
        "\\jmath": ("\\@jmath", "\u{e237}", .dualOutputDotless, 789),
    ]
}
