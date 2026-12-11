import SwiftMathModel

/// KaTeX's rendering of a formula that does not parse when `throwOnError` is
/// false (katex.ts renderError): the source text itself in the error colour.
package enum KaTeXErrorSource {
    /// TeX that draws `text` verbatim in `color` (`#rrggbb`).
    package static func source(for text: String, color: String) -> String {
        let escaped: [Character: String] = ["\\": "\\textbackslash{}", "{": "\\{", "}": "\\}", "$": "\\$", "&": "\\&",
            "#": "\\#", "%": "\\%", "_": "\\_", "^": "\\textasciicircum{}", "~": "\\textasciitilde{}",
            "\n": " ", "\r": " ", "\t": " "]
        return "\\textcolor{" + color + "}{\\text{" + text.map { escaped[$0] ?? String($0) }.joined() + "}}"
    }
}
