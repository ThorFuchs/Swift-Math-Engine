/// Text-mode literal controls from the pinned KaTeX 0.19.1 symbol registry.
/// Resolve only after caller macros have had their normal opportunity to expand.
package enum TextControlLiteral {
    package static func resolve(_ spelling: String) -> (kind: TextNodeIntent.LeafKind, logical: String)? {
        switch spelling {
        case "\\%", "\\$", "\\{", "\\}", "\\_", "\\#", "\\&":
            return (.ordinary, String(spelling.dropFirst()))
        case "\\textdollar": return (.ordinary, "$")
        case "\\textunderscore": return (.ordinary, "_")
        case "\\textbraceleft": return (.ordinary, "{")
        case "\\textbraceright": return (.ordinary, "}")
        case "\\textless": return (.ordinary, "<")
        case "\\textgreater": return (.ordinary, ">")
        case "\\textbar": return (.ordinary, "|")
        case "\\textasciitilde": return (.ordinary, "~")
        case "\\textbackslash": return (.ordinary, "\\")
        case "\\textasciicircum": return (.ordinary, "^")
        case "\\lbrack": return (.ordinary, "[")
        case "\\rbrack": return (.ordinary, "]")
        case "\\ ", "\\space", "\\nobreakspace":
            return (.space, "\u{00a0}")
        default:
            return nil
        }
    }
}
