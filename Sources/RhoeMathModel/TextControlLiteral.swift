/// Text-mode literal controls from the pinned KaTeX 0.19.1 symbol registry.
/// Resolve only after caller macros have had their normal opportunity to expand.
package enum TextControlLiteral {
    /// Text-mode ligatures from the pinned registry, after expansion.
    package static func ligature(_ spelling: String) -> String? {
        switch spelling {
        case "--": "–"
        case "---": "—"
        case "`": "‘"
        case "``": "“"
        case "'": "’"
        case "''": "”"
        default: nil
        }
    }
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
        case "·": return (.ordinary, "⋅")
        case "\\yen": return (.ordinary, "¥")
        case "\\circledR": return (.ordinary, "®")
        case "\\checkmark": return (.ordinary, "✓")
        case "\\maltese": return (.ordinary, "✠")
        case "\\textbardbl": return (.ordinary, "∥")
        case "\\varvdots": return (.ordinary, "⋮")
        case "\\S": return (.ordinary, "§")
        case "\\P": return (.ordinary, "¶")
        case "\\dag", "\\textdagger": return (.ordinary, "†")
        case "\\ddag", "\\textdaggerdbl": return (.ordinary, "‡")
        case "\\textellipsis", "\\ldots": return (.ordinary, "…")
        case "\\i": return (.ordinary, "ı")
        case "\\j": return (.ordinary, "ȷ")
        case "\\ss": return (.ordinary, "ß")
        case "\\ae": return (.ordinary, "æ")
        case "\\oe": return (.ordinary, "œ")
        case "\\o": return (.ordinary, "ø")
        case "\\AE": return (.ordinary, "Æ")
        case "\\OE": return (.ordinary, "Œ")
        case "\\O": return (.ordinary, "Ø")
        case "\\textendash": return (.ordinary, "–")
        case "\\textemdash": return (.ordinary, "—")
        case "\\textquoteleft": return (.ordinary, "‘")
        case "\\textquoteright": return (.ordinary, "’")
        case "\\textquotedblleft": return (.ordinary, "“")
        case "\\textquotedblright": return (.ordinary, "”")
        case "\\degree", "\\textdegree": return (.ordinary, "°")
        case "\\pounds", "\\textsterling": return (.ordinary, "£")
        case "\\ ", "\\space", "\\nobreakspace":
            return (.space, "\u{00a0}")
        default:
            return nil
        }
    }
}
