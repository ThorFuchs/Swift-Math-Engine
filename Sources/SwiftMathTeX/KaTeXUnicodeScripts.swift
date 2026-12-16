import Foundation

/// KaTeX's readings of Unicode characters in math: superscript and
/// subscript characters after a base (src/unicodeSupOrSub.ts) and accented
/// letters (src/unicodeSymbols.js with src/unicodeAccents.js).
enum KaTeXUnicodeScripts {
    /// The subscript characters of ``mapped``.
    static let subscripts: Set<String> = Set("₊₋₌₍₎₀₁₂₃₄₅₆₇₈₉ₐₑₕᵢⱼₖₗₘₙₒₚᵣₛₜᵤᵥₓᵦᵧᵨᵩᵪ".map(String.init))

    /// Each superscript or subscript character and what it stands for.
    static let mapped: [String: String] = {
        let pairs: [(String, String)] = [
            ("₊₋₌₍₎₀₁₂₃₄₅₆₇₈₉", "+-=()0123456789"),
            ("\u{2090}\u{2091}\u{2095}\u{1D62}\u{2C7C}\u{2096}\u{2097}\u{2098}\u{2099}\u{2092}\u{209A}\u{1D63}\u{209B}\u{209C}\u{1D64}\u{1D65}\u{2093}",
             "aehijklmnoprstuvx"),
            ("\u{1D66}\u{1D67}\u{1D68}\u{1D69}\u{1D6A}", "βγρ\u{03D5}χ"),
            ("⁺⁻⁼⁽⁾⁰¹²³⁴⁵⁶⁷⁸⁹", "+-=()0123456789"),
            ("\u{1D2C}\u{1D2E}\u{1D30}\u{1D31}\u{1D33}\u{1D34}\u{1D35}\u{1D36}\u{1D37}\u{1D38}\u{1D39}\u{1D3A}\u{1D3C}\u{1D3E}\u{1D3F}\u{1D40}\u{1D41}\u{2C7D}\u{1D42}",
             "ABDEGHIJKLMNOPRTUVW"),
            ("\u{1D43}\u{1D47}\u{1D9C}\u{1D48}\u{1D49}\u{1DA0}\u{1D4D}\u{02B0}\u{2071}\u{02B2}\u{1D4F}\u{02E1}\u{1D50}\u{207F}\u{1D52}\u{1D56}\u{02B3}\u{02E2}\u{1D57}\u{1D58}\u{1D5B}\u{02B7}\u{02E3}\u{02B8}\u{1DBB}",
             "abcdefghijklmnoprstuvwxyz"),
            ("\u{1D5D}\u{1D5E}\u{1D5F}\u{1D60}\u{1D61}\u{1DBF}", "βγδ\u{03D5}χθ"),
        ]
        var result: [String: String] = [:]
        for (from, to) in pairs {
            for (character, meaning) in zip(from, to) { result[String(character)] = String(meaning) }
        }
        return result
    }()

    /// Tokens after which a script character has no base and is read as a
    /// symbol, as at the start of a group or of a cell.
    static let noBase: Set<String> = ["{", "[", "&", "^", "_", "\\\\", "\\cr", "\\newline", "\\left", "\\middle",
                                      "\\over", "\\atop", "\\choose", "\\brace", "\\brack", "\\above"]

    /// KaTeX's math accents for the combining marks of an accented letter.
    private static let accents: [Unicode.Scalar: String] = [
        "\u{0301}": "\\acute", "\u{0300}": "\\grave", "\u{0308}": "\\ddot", "\u{0303}": "\\tilde",
        "\u{0304}": "\\bar", "\u{0306}": "\\breve", "\u{030C}": "\\check", "\u{0302}": "\\hat",
        "\u{0307}": "\\dot", "\u{030A}": "\\mathring"]
    private static let letters = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZαβγδεϵζηθϑικλμνξοπϖρϱςστυφϕχψωΓΔΘΛΞΠΣΥΦΨΩ".unicodeScalars)

    /// An accented letter as its base letter and its math accents, innermost
    /// first; nil for any other character.
    static func accented(_ spelling: String) -> (base: String, accents: [String])? {
        guard spelling.unicodeScalars.count == 1, let scalar = spelling.unicodeScalars.first, scalar.value >= 0x80,
              spelling.precomposedStringWithCanonicalMapping == spelling else { return nil }
        let parts = Array(spelling.decomposedStringWithCanonicalMapping.unicodeScalars)
        guard parts.count > 1, letters.contains(parts[0]) else { return nil }
        let marks = parts.dropFirst().compactMap { accents[$0] }
        guard marks.count == parts.count - 1 else { return nil }
        return (String(parts[0]), marks)
    }
}
