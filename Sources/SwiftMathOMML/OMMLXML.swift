import Foundation
import SwiftMathModel

/// The properties of one math run: its math style (`m:rPr`) and its
/// character formatting (`w:rPr`).
struct OMMLRunProperties: Hashable {
    /// `m:sty`: p, b, i or bi; nil leaves Word's default (italic letters).
    var style: String?
    /// `m:nor`: ordinary text, without math italics and math spacing.
    var normalText = false
    /// Text formatting of `m:nor` runs.
    var bold = false
    var italic = false
    /// `w:color` as six hex digits.
    var color: String?
    /// `w:shd` fill as six hex digits.
    var shading: String?
}

/// OMML serialization. Everything from the formula's own text goes through
/// ``escape(_:)``: it is only ever the content of `m:t`, never markup or an
/// attribute. Attribute values come from closed vocabularies of the exporter.
enum OMMLXML {
    /// Text content: `&`, `<` and `>` escaped, characters that XML 1.0
    /// does not allow dropped.
    static func escape(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.utf8.count)
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "\t", "\n", "\r": out.unicodeScalars.append(scalar)
            default:
                let value = scalar.value
                if value < 0x20 || value == 0xFFFE || value == 0xFFFF { continue }
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    /// An attribute value for `m:val`, such as a delimiter or accent character.
    static func value(_ text: String) -> String { escape(text) }

    /// `m:rPr` and `w:rPr` for a run, or the empty string.
    static func runProperties(_ p: OMMLRunProperties) -> String {
        var out = ""
        if p.normalText { out += "<m:rPr><m:nor/></m:rPr>" }
        else if let style = p.style { out += "<m:rPr><m:sty m:val=\"" + style + "\"/></m:rPr>" }
        out += characterProperties(p)
        return out
    }

    /// `w:rPr` with the run's character formatting, or the empty string.
    static func characterProperties(_ p: OMMLRunProperties) -> String {
        var inner = ""
        if p.normalText {
            if p.bold { inner += "<w:b/>" }
            if p.italic { inner += "<w:i/>" }
        }
        if let color = p.color { inner += "<w:color w:val=\"" + color + "\"/>" }
        if let fill = p.shading { inner += "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"" + fill + "\"/>" }
        return inner.isEmpty ? "" : "<w:rPr>" + inner + "</w:rPr>"
    }

    /// `m:ctrlPr` carrying the color of a structure's own glyphs (bars, signs, fences).
    static func controlProperties(_ p: OMMLRunProperties) -> String {
        guard p.color != nil || p.shading != nil else { return "" }
        var plain = p
        plain.normalText = false
        return "<m:ctrlPr>" + characterProperties(plain) + "</m:ctrlPr>"
    }

    /// One run of text.
    static func run(_ text: String, _ p: OMMLRunProperties) -> String {
        let escaped = escape(text)
        let space = text.first.map(\.isWhitespace) == true || text.last.map(\.isWhitespace) == true ? " xml:space=\"preserve\"" : ""
        return "<m:r>" + runProperties(p) + "<m:t" + space + ">" + escaped + "</m:t></m:r>"
    }

    /// `w:color`'s six hex digits.
    static func hex(_ color: DisplayColor) -> String {
        func byte(_ value: UInt8) -> String {
            let digits = String(value, radix: 16, uppercase: true)
            return value < 16 ? "0" + digits : digits
        }
        return byte(color.red) + byte(color.green) + byte(color.blue)
    }

    /// An on/off property such as `<m:degHide m:val="1"/>`.
    static func on(_ name: String) -> String { "<m:" + name + " m:val=\"1\"/>" }

    /// A property with a value such as `<m:chr m:val="∑"/>`.
    static func property(_ name: String, _ value: String) -> String { "<m:" + name + " m:val=\"" + self.value(value) + "\"/>" }

    /// An argument element such as `m:e`, `m:num` or `m:sub`.
    static func argument(_ name: String, _ content: String) -> String {
        content.isEmpty ? "<m:" + name + "/>" : "<m:" + name + ">" + content + "</m:" + name + ">"
    }
}
