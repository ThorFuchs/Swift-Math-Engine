import Foundation

/// Writes the presentation tree as MathML 3 for the interchange of ODF
/// formulas: no CSS, no classes, no attributes outside MathML 3, so that
/// Word, converters and screen readers read it as written.
enum ODFMathML {
    static func write(_ node: ODFNode) -> String {
        var out = ""
        write(node, into: &out)
        return out
    }

    private static func write(_ node: ODFNode, into out: inout String) {
        switch node {
        case .identifier(let text, let variant):
            var attributes = ""
            switch variant {
            case .automatic: break
            case .upright: if text.unicodeScalars.count == 1 && !isMathAlphanumeric(text) { attributes = " mathvariant=\"normal\"" }
            case .italic: if text.unicodeScalars.count > 1 { attributes = " mathvariant=\"italic\"" }
            case .bold: attributes = " mathvariant=\"bold\""
            case .boldItalic: attributes = " mathvariant=\"bold-italic\""
            }
            out += "<mi" + attributes + ">" + ODFXML.escape(text) + "</mi>"
        case .number(let digits):
            out += "<mn>" + ODFXML.escape(digits) + "</mn>"
        case .symbol(let character, let role):
            var attributes = ""
            switch role {
            case .open, .close: attributes = " stretchy=\"false\""
            case .punctuation: attributes = " separator=\"true\""
            case .prefix: attributes = " form=\"prefix\""
            case .ordinary, .binary, .relation: break
            }
            out += "<mo" + attributes + ">" + ODFXML.escape(character) + "</mo>"
        case .text(let text, let style):
            out += "<mtext" + variant(style) + ">" + ODFXML.escape(text) + "</mtext>"
        case .row(let items):
            if items.count == 1 { write(items[0], into: &out); return }
            out += "<mrow>"
            for item in items { write(item, into: &out) }
            out += "</mrow>"
        case .fraction(let numerator, let denominator, let bar):
            out += bar ? "<mfrac>" : "<mfrac linethickness=\"0\">"
            argument(numerator, into: &out)
            argument(denominator, into: &out)
            out += "</mfrac>"
        case .root(let radicand, let index):
            if let index {
                out += "<mroot>"
                argument(radicand, into: &out)
                argument(index, into: &out)
                out += "</mroot>"
            } else {
                out += "<msqrt>"
                write(radicand, into: &out)
                out += "</msqrt>"
            }
        case .scripts(let base, let sub, let sup, let limits):
            scripts(base, sub, sup, limits: limits, into: &out)
        case .prescripts(let base, let sub, let sup):
            out += "<mmultiscripts>"
            argument(base, into: &out)
            out += "<mprescripts/>"
            if let sub { argument(sub, into: &out) } else { out += "<none/>" }
            if let sup { argument(sup, into: &out) } else { out += "<none/>" }
            out += "</mmultiscripts>"
        case .largeOperator(let character, let sub, let sup, let limits, let operand):
            var inner = "<mo largeop=\"true\" movablelimits=\"false\">" + ODFXML.escape(character) + "</mo>"
            scriptsWithBase(&inner, sub, sup, limits: limits)
            if let operand, !operand.isEmpty {
                out += "<mrow>" + inner
                write(operand, into: &out)
                out += "</mrow>"
            } else {
                out += inner
            }
        case .function(let name, let sub, let sup, let limits, let operand):
            var base = "<mi>" + ODFXML.escape(name) + "</mi>"
            if sub != nil || sup != nil { scriptsWithBase(&base, sub, sup, limits: limits) }
            if let operand, !operand.isEmpty {
                out += "<mrow>" + base + "<mo>\u{2061}</mo>"
                write(operand, into: &out)
                out += "</mrow>"
            } else {
                out += base
            }
        case .fence(let open, let close, let segments, let separator):
            out += "<mrow>"
            if !open.character.isEmpty { out += "<mo fence=\"true\" stretchy=\"true\">" + ODFXML.escape(open.character) + "</mo>" }
            for (index, segment) in segments.enumerated() {
                if index > 0, let separator {
                    out += "<mo stretchy=\"true\">" + ODFXML.escape(separator.character) + "</mo>"
                }
                write(segment, into: &out)
            }
            if !close.character.isEmpty { out += "<mo fence=\"true\" stretchy=\"true\">" + ODFXML.escape(close.character) + "</mo>" }
            out += "</mrow>"
        case .table(let rows, let alignments, let spacing):
            var attributes = ""
            if !alignments.isEmpty { attributes += " columnalign=\"" + alignments.map(\.rawValue).joined(separator: " ") + "\"" }
            if spacing == .alignment, alignments.count > 1 {
                attributes += " columnspacing=\"" + (1..<alignments.count).map { $0 % 2 == 1 ? "0em" : "1em" }.joined(separator: " ") + "\""
            }
            out += "<mtable" + attributes + ">"
            for row in rows {
                out += "<mtr>"
                for cell in row {
                    out += "<mtd>"
                    write(cell, into: &out)
                    out += "</mtd>"
                }
                out += "</mtr>"
            }
            out += "</mtable>"
        case .accent(let base, let accent):
            if accent == .strike {
                out += "<menclose notation=\"horizontalstrike\">"
                write(base, into: &out)
                out += "</menclose>"
                return
            }
            let (character, below, stretchy) = mark(accent)
            out += below ? "<munder accentunder=\"true\">" : "<mover accent=\"true\">"
            argument(base, into: &out)
            out += "<mo" + (stretchy ? " stretchy=\"true\"" : " stretchy=\"false\"") + ">" + ODFXML.escape(character) + "</mo>"
            out += below ? "</munder>" : "</mover>"
        case .brace(let base, let above, let label):
            let element = above ? "mover" : "munder"
            if label != nil { out += "<" + element + ">" }
            out += "<" + element + ">"
            argument(base, into: &out)
            out += "<mo stretchy=\"true\">" + (above ? "\u{23DE}" : "\u{23DF}") + "</mo></" + element + ">"
            if let label {
                argument(label, into: &out)
                out += "</" + element + ">"
            }
        case .stacked(let base, let mark, let above):
            let element = above ? "mover" : "munder"
            out += "<" + element + ">"
            argument(base, into: &out)
            out += "<mo>" + ODFXML.escape(mark) + "</mo></" + element + ">"
        case .color(let body, let color):
            out += "<mstyle mathcolor=\"#" + color.hex + "\">"
            write(body, into: &out)
            out += "</mstyle>"
        case .background(let body, let color):
            out += "<mstyle mathbackground=\"#" + color.hex + "\">"
            write(body, into: &out)
            out += "</mstyle>"
        case .size(let body, let factor):
            out += "<mstyle mathsize=\"" + ODFXML.number(factor * 100) + "%\">"
            write(body, into: &out)
            out += "</mstyle>"
        case .phantom(let body):
            out += "<mphantom>"
            write(body, into: &out)
            out += "</mphantom>"
        case .enclose(let body, let notations):
            out += "<menclose notation=\"" + notations.joined(separator: " ") + "\">"
            write(body, into: &out)
            out += "</menclose>"
        case .space(let em):
            out += "<mspace width=\"" + ODFXML.number(em) + "em\"/>"
        }
    }

    /// One argument of a schema-fixed element: exactly one child.
    private static func argument(_ node: ODFNode, into out: inout String) {
        if case .row(let items) = node, items.count != 1 {
            out += "<mrow>"
            for item in items { write(item, into: &out) }
            out += "</mrow>"
        } else {
            write(node, into: &out)
        }
    }

    private static func scripts(_ base: ODFNode, _ sub: ODFNode?, _ sup: ODFNode?, limits: Bool, into out: inout String) {
        var baseXML = ""
        argument(base, into: &baseXML)
        scriptsWithBase(&baseXML, sub, sup, limits: limits)
        out += baseXML
    }

    private static func scriptsWithBase(_ base: inout String, _ sub: ODFNode?, _ sup: ODFNode?, limits: Bool) {
        let element: String
        switch (sub != nil, sup != nil, limits) {
        case (true, true, true): element = "munderover"
        case (true, false, true): element = "munder"
        case (false, true, true): element = "mover"
        case (true, true, false): element = "msubsup"
        case (true, false, false): element = "msub"
        case (false, true, false): element = "msup"
        case (false, false, _): return
        }
        var out = "<" + element + ">" + base
        if let sub { argument(sub, into: &out) }
        if let sup { argument(sup, into: &out) }
        base = out + "</" + element + ">"
    }

    private static func variant(_ style: ODFTextStyle) -> String {
        switch (style.family, style.bold, style.italic) {
        case (.serif, false, false): return ""
        case (.serif, true, false): return " mathvariant=\"bold\""
        case (.serif, false, true): return " mathvariant=\"italic\""
        case (.serif, true, true): return " mathvariant=\"bold-italic\""
        case (.sans, false, false): return " mathvariant=\"sans-serif\""
        case (.sans, true, false): return " mathvariant=\"bold-sans-serif\""
        case (.sans, false, true): return " mathvariant=\"sans-serif-italic\""
        case (.sans, true, true): return " mathvariant=\"sans-serif-bold-italic\""
        case (.monospace, _, _): return " mathvariant=\"monospace\""
        }
    }

    /// The character, placement and stretching of an accent in MathML.
    static func mark(_ accent: ODFAccent) -> (String, below: Bool, stretchy: Bool) {
        switch accent {
        case .acute: ("\u{00B4}", false, false)
        case .grave: ("`", false, false)
        case .ddot: ("\u{00A8}", false, false)
        case .dddot: ("\u{20DB}", false, false)
        case .tilde: ("~", false, false)
        case .bar: ("\u{00AF}", false, false)
        case .breve: ("\u{02D8}", false, false)
        case .check: ("\u{02C7}", false, false)
        case .hat: ("^", false, false)
        case .vec: ("\u{20D7}", false, false)
        case .dot: ("\u{02D9}", false, false)
        case .ring: ("\u{02DA}", false, false)
        case .harpoon: ("\u{20D1}", false, false)
        case .widehat: ("^", false, true)
        case .widetilde: ("~", false, true)
        case .widevec: ("\u{2192}", false, true)
        case .wideharpoon: ("\u{21C0}", false, true)
        case .overline: ("\u{00AF}", false, true)
        case .underline: ("_", true, true)
        case .strike: ("", false, false)
        }
    }

    static func isMathAlphanumeric(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x1D400...0x1D7FF).contains($0.value) || "ℂℊℋℌℍℎℐℑℒℓℕℙℚℛℜℝℤℨℬℭℯℰℱℳℴ".unicodeScalars.contains($0) }
    }
}

/// XML text for both outputs. Everything from the formula's own text goes
/// through ``escape(_:)``; names and attribute values come from the exporter.
enum ODFXML {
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

    /// A decimal number with at most four places and no trailing zeros.
    static func number(_ value: Double) -> String {
        var text = String(format: "%.4f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text == "-0" ? "0" : text
    }
}
