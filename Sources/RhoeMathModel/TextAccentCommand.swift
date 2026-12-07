/// The finite text-accent registration in KaTeX 0.19.1 accent.ts. This is
/// descriptive typed data: declaring it does not enable parsing or output.
public enum TextAccentCommand: String, CaseIterable, Codable, Hashable, Sendable {
    case acute = "\\'"
    case grave = "\\`"
    case circumflex = "\\^"
    case tilde = "\\~"
    case macron = "\\="
    case breve = "\\u"
    case dot = "\\."
    case diaeresis = "\\\""
    case cedilla = "\\c"
    case ring = "\\r"
    case doubleAcute = "\\H"
    case caron = "\\v"
    case circled = "\\textcircled"

    /// Exact source unicodeAccents.js entry; circled has no corresponding
    /// combining-mark entry there. This is not a normalization instruction.
    public var combiningScalar: UInt32? {
        switch self {
        case .acute: 0x0301
        case .grave: 0x0300
        case .circumflex: 0x0302
        case .tilde: 0x0303
        case .macron: 0x0304
        case .breve: 0x0306
        case .dot: 0x0307
        case .diaeresis: 0x0308
        case .cedilla: 0x0327
        case .ring: 0x030a
        case .doubleAcute: 0x030b
        case .caron: 0x030c
        case .circled: nil
        }
    }

    /// Logical combining mark for authenticated text, including an enclosing circle.
    package var logicalCombiningScalar: UInt32 { combiningScalar ?? 0x20dd }

    /// Pinned text-mode logical accent glyph; this does not select a font or
    /// assert a physical glyph, geometry, shaping, or browser result.
    public var presentationScalar: UInt32 {
        switch self {
        case .acute: 0x02ca
        case .grave: 0x02cb
        case .circumflex: 0x02c6
        case .tilde: 0x02dc
        case .macron: 0x02c9
        case .breve: 0x02d8
        case .dot: 0x02d9
        case .diaeresis: 0x00a8
        case .cedilla: 0x00b8
        case .ring: 0x02da
        case .doubleAcute: 0x02dd
        case .caron: 0x02c7
        case .circled: 0x25ef
        }
    }
}
