import Foundation
import SwiftMathModel

/// The math class Typst 0.15.1 gives an item. `normal` stands for every
/// class that Typst spaces like an ordinary atom (alphabetic, diacritic,
/// special, glyph part and space).
enum TypstClass: String, Sendable {
    case normal, unary, vary, binary, relation, opening, closing, punctuation, large, fence

    /// The class Typst gives a single character.
    static func of(_ scalar: Unicode.Scalar) -> TypstClass {
        let value = scalar.value
        var low = 0, high = ranges.count - 1
        while low <= high {
            let mid = (low + high) / 2
            let (first, last, cls) = ranges[mid]
            if value < first { high = mid - 1 } else if value > last { low = mid + 1 } else { return cls }
        }
        return .normal
    }

    /// The class Typst gives a string of one scalar; any other string is normal.
    static func of(_ text: String) -> TypstClass {
        let scalars = text.unicodeScalars
        guard scalars.count == 1, let scalar = scalars.first else { return .normal }
        return of(scalar)
    }

    /// The name `class("…", x)` takes for this class.
    var name: String { self == .large ? "large" : rawValue }

    /// Whether Typst spaces an item of this class like an ordinary atom.
    var spacesAsNormal: Bool { self == .normal || self == .unary }
}

extension AtomClass {
    /// The Typst class with the same spacing, as `class("…", x)` names it.
    /// Typst has no inner class; inner atoms are normal and the exporter adds
    /// the missing spaces itself.
    var typst: TypstClass {
        switch self {
        case .ordinary, .inner: .normal
        case .operator: .large
        case .binary: .binary
        case .relation: .relation
        case .open: .opening
        case .close: .closing
        case .punctuation: .punctuation
        }
    }
}

/// Typst source syntax: escaping, numbers and lengths. Everything the
/// exporter writes from the formula's own text goes through these helpers,
/// so a source can never produce Typst code.
enum TypstSyntax {
    /// A character in math mode: ASCII letters and digits as they are,
    /// whitespace, controls and format characters as `\u{…}`, everything
    /// else behind a backslash. The backslash keeps Typst from reading
    /// shorthands (`->`, `<=`), pairing brackets into `lr` and reading
    /// syntax characters (`#`, `$`, `"`, `_`, `^`, `&`, `/`).
    static func escape(_ scalar: Unicode.Scalar) -> String {
        if scalar.isASCII, scalar.properties.isAlphabetic || ("0"..."9").contains(scalar) { return String(scalar) }
        if scalar == "\n" || scalar == "\r" { return "" }
        switch scalar.properties.generalCategory {
        case .spaceSeparator, .lineSeparator, .paragraphSeparator, .control, .format, .surrogate, .privateUse, .unassigned:
            return "\\u{" + String(scalar.value, radix: 16, uppercase: true) + "}"
        default:
            return "\\" + String(scalar)
        }
    }

    /// A run of characters in math mode, one item per character. Adjacent
    /// ASCII letters and digits are kept apart by a space, so that `ab` is
    /// two variables and not the identifier `ab`.
    static func escape(_ text: String) -> String {
        var out = ""
        for scalar in text.unicodeScalars {
            let piece = escape(scalar)
            if let last = out.unicodeScalars.last, isAlphanumeric(last), let first = piece.unicodeScalars.first,
               isAlphanumeric(first), !(isDigit(last) && isDigit(first)) {
                out += " "
            }
            out += piece
        }
        return out
    }

    /// A Typst string literal. In math it is upright text.
    static func string(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\": out += "\\\\"
            case "\"": out += "\\\""
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.properties.generalCategory == .control {
                    out += "\\u{" + String(scalar.value, radix: 16, uppercase: true) + "}"
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }

    /// A number with at most four decimals and no trailing zeros.
    static func number(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        let rounded = (value * 10_000).rounded() / 10_000
        if rounded == 0 { return "0" }
        var text = String(format: "%.4f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    /// Points per unit, as TeX defines them.
    private static func points(_ unit: FeatureLengthUnit) -> Double? {
        switch unit {
        case .pt: 1
        case .bp: 72.27 / 72
        case .mm: 72.27 / 25.4
        case .cm: 72.27 / 2.54
        case .in: 72.27
        case .pc: 12
        case .dd: 1238.0 / 1157
        case .cc: 14856.0 / 1157
        case .nd: 685.0 / 642
        case .nc: 1370.0 / 107
        case .sp: 1.0 / 65536
        case .px: 72.27 / 96
        case .em, .ex, .mu: nil
        }
    }

    /// The length in em when it is relative to the font, in points otherwise.
    /// KaTeX's ex is the x-height of its Main font, 0.431 em; a mu is 1/18 em.
    static func length(_ length: FeatureLength) -> (value: Double, unit: String) {
        switch length.unit {
        case .mu: (length.value / 18, "em")
        case .em: (length.value, "em")
        case .ex: (length.value * 0.431, "em")
        default: (length.value * (points(length.unit) ?? 1), "pt")
        }
    }

    /// A Typst length literal such as `0.5em` or `-2pt`.
    static func lengthLiteral(_ value: FeatureLength) -> String {
        let (number, unit) = length(value)
        return Self.number(number) + unit
    }

    /// `#rgb("#rrggbb")`, with an alpha byte when the color is not opaque.
    static func color(_ color: DisplayColor) -> String {
        func hex(_ byte: UInt8) -> String { (byte < 16 ? "0" : "") + String(byte, radix: 16) }
        var digits = hex(color.red) + hex(color.green) + hex(color.blue)
        if color.alpha != 255 { digits += hex(color.alpha) }
        return "rgb(\"#" + digits + "\")"
    }

    static func isAlphanumeric(_ scalar: Unicode.Scalar) -> Bool {
        scalar.isASCII && (scalar.properties.isAlphabetic || isDigit(scalar))
    }

    static func isDigit(_ scalar: Unicode.Scalar) -> Bool { ("0"..."9").contains(scalar) }

    /// Joins items of a row. Items are written next to each other: Typst
    /// turns whitespace next to text, fences and boxes into visible space.
    /// Only two alphanumeric ends get a space, so that `a b` stays two items.
    static func join(_ parts: [String]) -> String {
        var out = ""
        for part in parts where !part.isEmpty {
            if let last = out.unicodeScalars.last, let first = part.unicodeScalars.first,
               isAlphanumeric(last), isAlphanumeric(first) {
                out += " "
            }
            out += part
        }
        return out
    }

    /// Whether `text` is one item to Typst, so that a script attaches to all
    /// of it: an escaped character, a letter, a number, a string, a name or
    /// one function call.
    static func isSingleItem(_ text: String) -> Bool {
        let scalars = Array(text.unicodeScalars)
        guard let first = scalars.first else { return false }
        if first == "\\" {
            if scalars.count == 2 { return true }
            if scalars.count > 3, scalars[1] == "u", scalars[2] == "{", scalars.last == "}",
               !scalars[3..<(scalars.count - 1)].contains("}") { return true }
            return false
        }
        if scalars.count == 1 {
            return !" \"#$(),;&_^'".unicodeScalars.contains(first)
        }
        if scalars.allSatisfy(isDigit) { return true }
        if first == "\"" { return stringEnd(scalars, from: 0) == scalars.count - 1 }
        var index = first == "#" ? 1 : 0
        guard index < scalars.count, ("a"..."z").contains(scalars[index]) else { return false }
        while index < scalars.count, ("a"..."z").contains(scalars[index]) || scalars[index] == "." || scalars[index] == "-"
            || ("A"..."Z").contains(scalars[index]) {
            index += 1
        }
        if index == scalars.count { return first != "#" }
        guard scalars[index] == "(" else { return false }
        return closingParenthesis(scalars, from: index) == scalars.count - 1
    }

    /// The index of the quote that ends the string starting at `start`.
    private static func stringEnd(_ scalars: [Unicode.Scalar], from start: Int) -> Int? {
        var index = start + 1
        while index < scalars.count {
            if scalars[index] == "\\" { index += 2; continue }
            if scalars[index] == "\"" { return index }
            index += 1
        }
        return nil
    }

    /// The index of the parenthesis that closes the one at `start`.
    private static func closingParenthesis(_ scalars: [Unicode.Scalar], from start: Int) -> Int? {
        var depth = 0, index = start
        while index < scalars.count {
            switch scalars[index] {
            case "\\": index += 1
            case "\"": guard let end = stringEnd(scalars, from: index) else { return nil }; index = end
            case "(": depth += 1
            case ")":
                depth -= 1
                if depth == 0 { return index }
            default: break
            }
            index += 1
        }
        return nil
    }
}
