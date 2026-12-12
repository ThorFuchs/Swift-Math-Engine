import SwiftMathModel

/// KaTeX's rendering of a formula that does not parse when `throwOnError` is
/// false (katex.ts renderError): the source text itself in the error colour.
package enum KaTeXErrorSource {
    /// TeX that draws `text` verbatim in `color` (`#rrggbb`).
    package static func source(for text: String, color: String) -> String {
        "\\textcolor{" + color + "}{\\text{" + textMode(text) + "}}"
    }

    /// TeX that sets `text` character for character in text mode.
    package static func textMode(_ text: String) -> String {
        let escaped: [Character: String] = ["\\": "\\textbackslash ", "{": "\\{", "}": "\\}", "$": "\\$", "&": "\\&",
            "#": "\\#", "%": "\\%", "_": "\\_", "^": "\\textasciicircum ", "~": "\\textasciitilde ",
            "\n": " ", "\r": " ", "\t": " "]
        // A control word ends at a space, which the lexer drops; before a
        // space of the text an empty group ends it instead.
        let characters = Array(text)
        return characters.indices.map { index in
            guard var out = escaped[characters[index]] else { return String(characters[index]) }
            if out.hasSuffix(" "), index + 1 < characters.count, characters[index + 1].isWhitespace {
                out = out.dropLast() + "{}"
            }
            return out
        }.joined()
    }
}
