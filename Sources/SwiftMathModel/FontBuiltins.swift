import Foundation

/// Only the twelve pinned font companions. Font-command aliases are functions, not macros.
package struct FontBuiltinDefinition: Codable, Hashable, Sendable {
    package let macroName: String
    package let path: String
    package let blobSHA: String
    package let line: Int
    package let replacement: SourceDocument
    package let alphabet: MathAlphabet
    package let target: String
    package init(macroName: String) throws {
        guard let value = Self.definitions[macroName] else { throw ContractError.invalid("Unknown finite font companion") }
        self.macroName = macroName; path = "src/macros.ts"
        blobSHA = "02532b2d49256c9c55a5c9ad88c2d0735ee1b58f"; line = value.0
        alphabet = value.2; target = value.3
        replacement = .init(key: .init(documentID: "katex:" + EngineContract.katexCommit + ":src/macros.ts:" + macroName, revision: 1),
            text: value.1, profile: .katex019)
    }
    package var definitionSpan: SourceSpan { .init(source: replacement.key, start: 0, end: replacement.text.utf8.count) }
    package func validate() throws {
        guard self == (try Self(macroName: macroName)) else { throw ContractError.invalid("Pinned font companion differs from its definition") }
    }
    package static let names = ["ℬ", "ℰ", "ℱ", "ℋ", "ℐ", "ℒ", "ℳ", "ℛ", "ℭ", "ℌ", "ℨ", "\\Bbbk"]
    private static let definitions: [String: (Int, String, MathAlphabet, String)] = [
        "ℬ": (257, "\\mathscr{B}", .script, "B"), "ℰ": (258, "\\mathscr{E}", .script, "E"), "ℱ": (259, "\\mathscr{F}", .script, "F"),
        "ℋ": (260, "\\mathscr{H}", .script, "H"), "ℐ": (261, "\\mathscr{I}", .script, "I"), "ℒ": (262, "\\mathscr{L}", .script, "L"),
        "ℳ": (263, "\\mathscr{M}", .script, "M"), "ℛ": (264, "\\mathscr{R}", .script, "R"), "ℭ": (265, "\\mathfrak{C}", .fraktur, "C"),
        "ℌ": (266, "\\mathfrak{H}", .fraktur, "H"), "ℨ": (267, "\\mathfrak{Z}", .fraktur, "Z"), "\\Bbbk": (270, "\\Bbb{k}", .doubleStruck, "k")
    ]
    private enum CodingKeys: String, CodingKey { case macroName, path, blobSHA, line, replacement, alphabet, target }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        macroName = try c.decode(String.self, forKey: .macroName); path = try c.decode(String.self, forKey: .path)
        blobSHA = try c.decode(String.self, forKey: .blobSHA); line = try c.decode(Int.self, forKey: .line)
        replacement = try c.decode(SourceDocument.self, forKey: .replacement)
        alphabet = try c.decode(MathAlphabet.self, forKey: .alphabet); target = try c.decode(String.self, forKey: .target); try validate()
    }
}
