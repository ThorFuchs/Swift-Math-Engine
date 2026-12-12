import Foundation
import SwiftMathCatalog
import SwiftMathModel

/// KaTeX symbols (src/symbols.ts) that the pinned registry snapshot lacks.
/// They join the parser's symbol table and never replace a registry entry.
enum KaTeXExtraSymbols {
    private static let symbolsBlob = "d6a02c26778cbe9169fbe6bbf65af49dbf9a4add"
    /// Each spelling names one admitted extension tuple by its text.
    private static let spellings: [(input: String, text: String)] = [("!", "!"), ("?", "?"),
        ("\\@ulcorner", "┌"), ("┌", "┌"), ("\\@urcorner", "┐"), ("┐", "┐"),
        ("\\@llcorner", "└"), ("└", "└"), ("\\@lrcorner", "┘"), ("┘", "┘"),
        ("\\origof", "⊶"), ("⊶", "⊶"), ("\\imageof", "⊷"), ("⊷", "⊷"), ("\\@not", "\u{E020}"), ("☺", "☺")]

    static let math: [SymbolDeclaration] = spellings.enumerated().map { index, entry in
        let tuple = SymbolAtomContract.katexExtensionTuples.first { $0.text == entry.text }!
        var json: [String: Any] = [
            "id": "katex-extra-\(index)", "input": entry.input, "text": tuple.text, "role": tuple.role.rawValue,
            "atomClass": tuple.atomClass.rawValue, "variant": tuple.variant.rawValue,
            "compatibilityFace": tuple.compatibilityFace.rawValue,
            "evidencePath": "src/symbols.ts", "evidenceBlobSHA": symbolsBlob]
        if let core = tuple.coreText { json["coreText"] = core }
        // The table is fixed source text; a failure here is a programming error.
        return try! JSONDecoder().decode(SymbolDeclaration.self, from: JSONSerialization.data(withJSONObject: json))
    }
}
