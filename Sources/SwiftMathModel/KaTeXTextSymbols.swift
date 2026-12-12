/// KaTeX's symbols.ts text-mode symbols beyond the plain ASCII letters:
/// the text control words, the characters text mode replaces, and the
/// Main-Regular characters an author may type directly. Each stands for one
/// character, which is both the MathML text and the drawn glyph.
package enum KaTeXTextSymbols {
    /// Text control words and the character each stands for.
    package static let commands: [String: String] = [
        "\\AE": "Æ", "\\O": "Ø", "\\OE": "Œ", "\\ae": "æ", "\\o": "ø", "\\oe": "œ", "\\ss": "ß",
        "\\i": "ı", "\\j": "ȷ", "\\P": "¶", "\\S": "§", "\\dag": "†", "\\ddag": "‡",
        "\\textdagger": "†", "\\textdaggerdbl": "‡", "\\degree": "°", "\\textdegree": "°",
        "\\pounds": "£", "\\textsterling": "£", "\\lbrack": "[", "\\rbrack": "]",
        "\\ldots": "…", "\\textellipsis": "…", "\\varvdots": "⋮",
        "\\textasciicircum": "^", "\\textasciitilde": "~", "\\textbackslash": "\\", "\\textbar": "|",
        "\\textbardbl": "∥", "\\textbraceleft": "{", "\\textbraceright": "}", "\\textdollar": "$",
        "\\textunderscore": "_", "\\textless": "<", "\\textgreater": ">",
        "\\textendash": "–", "\\textemdash": "—",
        "\\textquoteleft": "‘", "\\textquoteright": "’", "\\textquotedblleft": "“", "\\textquotedblright": "”"
    ]

    /// Characters that text mode replaces, ligatures first: quotes become
    /// curly quotes and the middle dot the dot operator.
    package static let replacements: [(spelling: [String], text: String)] = [
        (["'", "'"], "”"), (["`", "`"], "“"), (["'"], "’"), (["`"], "‘"), (["·"], "⋅")
    ]

    /// Parser.formLigatures: in text, --- is an em dash and -- an en dash.
    /// buildCommon.makeOrd splits them again in the typewriter font.
    package static let dashLigatures: [(spelling: [String], text: String)] = [
        (["-", "-", "-"], "—"), (["-", "-"], "–")
    ]

    /// Characters an author may type that stand for themselves.
    package static let characters: Set<String> = [
        "\"", "*", "<", ">", "@", "|", "Æ", "Ø", "Œ", "æ", "ø", "œ", "ß",
        "–", "—", "‘", "’", "“", "”", "…", "°", "Ð", "Þ", "þ"
    ]

    /// Latin letters no KaTeX font has; KaTeX measures them as another
    /// letter and leaves the glyph to the browser. Eth is drawn as D with a
    /// bar, as TeX's OT1 encoding builds it; thorn has no KaTeX glyph.
    package static let withoutKaTeXGlyph: Set<UInt32> = [0x00d0, 0x00de, 0x00fe]

    /// Text symbols KaTeX draws in a math font (AMS-Regular, or Math-Italic
    /// for the Planck constant), with their MathML text: they are drawn as
    /// the same symbol in math.
    package static let mathSymbols: [String: String] = [
        "\\checkmark": "✓", "\\circledR": "®", "\\maltese": "✠", "\\yen": "¥", "¥": "¥", "ð": "ð", "ℎ": "h"
    ]

    /// Characters whose fontMetricsData width differs from the Main-Regular
    /// glyph: KaTeX's HTML takes the browser's physical advance for them.
    package static let physicalAdvanceScalars: Set<UInt32> = [0x00b0]

    /// Mathematical symbols in text, which OpenType text faces lack: the
    /// OpenType backends draw them from the math font.
    package static let mathFontScalars: Set<UInt32> = [0x2225, 0x22c5, 0x22ee]

    /// The characters beyond printable ASCII these produce; each has
    /// Main-Regular metrics in KaTeX's fontMetricsData.
    package static let scalars: Set<UInt32> = [
        0x00a7, 0x00b0, 0x00b6, 0x00c6, 0x00d8, 0x00df, 0x00e6, 0x00f8, 0x0152, 0x0153,
        0x2013, 0x2014, 0x2018, 0x2019, 0x201c, 0x201d, 0x2020, 0x2021, 0x2026,
        0x2225, 0x22c5, 0x22ee, 0x00d0, 0x00de, 0x00fe
    ]
}
