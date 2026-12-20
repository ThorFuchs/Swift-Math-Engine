import Foundation

/// The formula as both outputs need it: a small presentation tree that the
/// exporter builds once from the notation tree, and that ``ODFMathML`` and
/// ``ODFStarMath`` write out. Every choice about the formula is made while
/// building it, so that the two outputs cannot disagree.
indirect enum ODFNode: Hashable, Sendable {
    /// A letter or other identifier character, as `mi`.
    case identifier(String, ODFVariant)
    /// Digits, as `mn`.
    case number(String)
    /// An operator character with its role in the row, as `mo`.
    case symbol(String, ODFSymbolRole)
    /// Text in the text font, as `mtext`.
    case text(String, ODFTextStyle)
    /// Items side by side.
    case row([ODFNode])
    case fraction(ODFNode, ODFNode, bar: Bool)
    case root(ODFNode, index: ODFNode?)
    /// Scripts to the side (`msub`), or above and below (`munder`) when `limits`.
    case scripts(ODFNode, sub: ODFNode?, sup: ODFNode?, limits: Bool)
    /// Scripts before a base, as `{}_a^b X`.
    case prescripts(ODFNode, sub: ODFNode?, sup: ODFNode?)
    /// A large operator with its limits and the operand it applies to.
    case largeOperator(String, sub: ODFNode?, sup: ODFNode?, limits: Bool, operand: ODFNode?)
    /// A named operator such as sin or lim, with its limits and operand.
    case function(String, sub: ODFNode?, sup: ODFNode?, limits: Bool, operand: ODFNode?)
    /// Growing delimiters around one or more segments, split by `separator`.
    case fence(open: ODFDelimiter, close: ODFDelimiter, [ODFNode], separator: ODFDelimiter?)
    /// A table; `alignments` has one entry per column.
    case table([[ODFNode]], alignments: [ODFAlignment], spacing: ODFTableSpacing)
    /// An accent or a line above or below.
    case accent(ODFNode, ODFAccent)
    /// A horizontal brace above or below, with its label.
    case brace(ODFNode, above: Bool, label: ODFNode?)
    /// A character above or below a base, not stretched (approximated decorations, arrows).
    case stacked(ODFNode, mark: String, above: Bool)
    case color(ODFNode, ODFColor)
    case background(ODFNode, ODFColor)
    /// A relative font size, such as 1.2 for \large.
    case size(ODFNode, Double)
    /// Space of the content's size, drawn empty.
    case phantom(ODFNode)
    /// A frame or strike, as MathML's `menclose` notations.
    case enclose(ODFNode, [String])
    /// Horizontal space in em; never negative.
    case space(Double)
}

/// How an identifier is drawn.
enum ODFVariant: Hashable, Sendable {
    /// The reader's default: italic for a single letter.
    case automatic
    case upright, italic, bold, boldItalic
}

/// The role of an operator character in its row.
enum ODFSymbolRole: Hashable, Sendable {
    case ordinary, binary, relation, open, close, punctuation, prefix
}

struct ODFTextStyle: Hashable, Sendable {
    var bold = false
    var italic = false
    var family: Family = .serif
    enum Family: Hashable, Sendable { case serif, sans, monospace }
}

/// A delimiter of a fence: its character, empty for none.
struct ODFDelimiter: Hashable, Sendable {
    let character: String
    static let none = ODFDelimiter(character: "")
}

enum ODFAlignment: String, Hashable, Sendable { case left, center, right }

/// Column spacing of a table: AMS alignments have none between their column pairs.
enum ODFTableSpacing: Hashable, Sendable { case matrix, alignment }

enum ODFAccent: Hashable, Sendable {
    case acute, grave, ddot, dddot, tilde, bar, breve, check, hat, vec, dot, ring, harpoon
    case widehat, widetilde, widevec, wideharpoon
    case overline, underline, strike
}

struct ODFColor: Hashable, Sendable {
    let red: UInt8, green: UInt8, blue: UInt8
    var hex: String {
        func byte(_ value: UInt8) -> String {
            let digits = String(value, radix: 16, uppercase: true)
            return value < 16 ? "0" + digits : digits
        }
        return byte(red) + byte(green) + byte(blue)
    }
}

extension ODFNode {
    /// A row of items, without a row around a single item.
    static func items(_ items: [ODFNode]) -> ODFNode {
        var flat: [ODFNode] = []
        for item in items {
            if case .row(let inner) = item { flat += inner } else { flat.append(item) }
        }
        return flat.count == 1 ? flat[0] : .row(flat)
    }

    static let empty = ODFNode.row([])

    var isEmpty: Bool {
        if case .row(let items) = self { return items.allSatisfy(\.isEmpty) }
        return false
    }
}
