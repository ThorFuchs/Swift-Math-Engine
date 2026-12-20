import Foundation

/// Writes the presentation tree as StarMath 5.0, the formula language of
/// LibreOffice Math, which reads it in place of the MathML.
///
/// Every keyword comes from the tables below, checked against the token table
/// of LibreOffice 24.2 (starmath/source/parse5.cxx). The formula's own text
/// only appears as single characters outside the reserved ones, or inside
/// double quotes.
enum ODFStarMath {
    static func write(_ node: ODFNode) -> String {
        expression(node)
    }

    // MARK: Vocabulary

    /// Relations with a keyword: LibreOffice spaces them and needs an operand on both sides.
    static let relations: [String: String] = [
        "=": "=", "\u{2260}": "<>", "<": "<", ">": ">", "\u{2264}": "<=", "\u{2265}": ">=", "\u{2A7D}": "leslant",
        "\u{2A7E}": "geslant", "\u{226A}": "<<", "\u{226B}": ">>", "\u{2248}": "approx", "\u{223C}": "sim", "\u{2243}": "simeq",
        "\u{2261}": "equiv", "\u{221D}": "prop", "\u{2225}": "parallel", "\u{22A5}": "ortho", "\u{2223}": "divides",
        "\u{2224}": "ndivides", "\u{2192}": "toward", "\u{21D0}": "dlarrow", "\u{21D4}": "dlrarrow", "\u{21D2}": "drarrow",
        "\u{227A}": "prec", "\u{227B}": "succ", "\u{227C}": "preccurlyeq", "\u{227D}": "succcurlyeq", "\u{227E}": "precsim",
        "\u{227F}": "succsim", "\u{2280}": "nprec", "\u{2281}": "nsucc", "\u{225D}": "def", "\u{2208}": "in", "\u{2209}": "notin",
        "\u{220B}": "owns", "\u{2282}": "subset", "\u{2286}": "subseteq", "\u{2283}": "supset", "\u{2287}": "supseteq",
        "\u{2284}": "nsubset", "\u{2288}": "nsubseteq", "\u{2285}": "nsupset", "\u{2289}": "nsupseteq", "\u{22B7}": "transl",
        "\u{22B6}": "transr",
    ]
    /// Binary operators with a keyword.
    static let binaries: [String: String] = [
        "+": "+", "-": "-", "\u{2212}": "-", "\u{00B1}": "+-", "\u{2213}": "-+", "\u{22C5}": "cdot", "\u{00B7}": "cdot",
        "\u{00D7}": "times", "\u{2217}": "*", "*": "*", "\u{00F7}": "div", "/": "/", "\u{2298}": "odivide", "\u{2299}": "odot",
        "\u{2296}": "ominus", "\u{2295}": "oplus", "\u{2297}": "otimes", "\u{2216}": "setminus", "\u{2229}": "intersection",
        "\u{222A}": "union", "\u{2227}": "and", "\u{2228}": "or",
    ]
    /// Binary operators that also stand before a single operand.
    static let unary: Set<String> = ["+", "-", "+-", "-+"]
    /// Large operators with a keyword; others are written with `oper`.
    static let largeOperators: [String: String] = [
        "\u{2211}": "sum", "\u{220F}": "prod", "\u{2210}": "coprod", "\u{222B}": "int", "\u{222C}": "iint", "\u{222D}": "iiint",
        "\u{222E}": "lint", "\u{222F}": "llint", "\u{2230}": "lllint",
    ]
    /// Growing delimiters after `left` and `right`.
    static func fenceKeyword(_ character: String, left: Bool) -> String? {
        switch character {
        case "": "none"
        case "(", ")", "[", "]": character
        case "{": "lbrace"
        case "}": "rbrace"
        case "\u{27E8}": "langle"
        case "\u{27E9}": "rangle"
        case "\u{2308}": "lceil"
        case "\u{2309}": "rceil"
        case "\u{230A}": "lfloor"
        case "\u{230B}": "rfloor"
        case "|", "\u{2223}": left ? "lline" : "rline"
        case "\u{2016}", "\u{2225}": left ? "ldline" : "rdline"
        case "\u{27E6}": "ldbracket"
        case "\u{27E7}": "rdbracket"
        default: nil
        }
    }
    /// Single delimiters that are not paired, escaped with a backslash.
    static let singleDelimiters: [String: String] = [
        "(": "\\(", ")": "\\)", "[": "\\[", "]": "\\]", "{": "\\{", "}": "\\}", "\u{27E8}": "\\langle", "\u{27E9}": "\\rangle",
        "\u{2308}": "\\lceil", "\u{2309}": "\\rceil", "\u{230A}": "\\lfloor", "\u{230B}": "\\rfloor", "|": "\\lline",
        "\u{2223}": "\\lline", "\u{2016}": "\\ldline", "\u{27E6}": "\\ldbracket", "\u{27E7}": "\\rdbracket",
    ]
    static func accentKeyword(_ accent: ODFAccent) -> String {
        switch accent {
        case .acute: "acute"
        case .grave: "grave"
        case .ddot: "ddot"
        case .dddot: "dddot"
        case .tilde: "tilde"
        case .bar: "bar"
        case .breve: "breve"
        case .check: "check"
        case .hat: "hat"
        case .vec: "vec"
        case .dot: "dot"
        case .ring: "circle"
        case .harpoon: "harpoon"
        case .widehat: "widehat"
        case .widetilde: "widetilde"
        case .widevec: "widevec"
        case .wideharpoon: "wideharpoon"
        case .overline: "overline"
        case .underline: "underline"
        case .strike: "overstrike"
        }
    }
    /// The words of LibreOffice 24.2's token table that a letter sequence could spell.
    static let keywords: Set<String> = [
        "abs", "acute", "aleph", "alignb", "alignc", "alignl", "alignm", "alignr", "alignt", "and", "approx", "arccos",
        "arccot", "arcosh", "arcoth", "arcsin", "arctan", "arsinh", "artanh", "backepsilon", "bar", "binom", "bold", "boper",
        "breve", "bslash", "cdot", "check", "circ", "circle", "color", "coprod", "cos", "cosh", "cot", "coth", "csub", "csup",
        "dddot", "ddot", "def", "div", "divides", "dlarrow", "dlrarrow", "dot", "dotsaxis", "dotsdiag", "dotsdown",
        "dotslow", "dotsup", "dotsvert", "downarrow", "drarrow", "emptyset", "equiv", "evaluate", "exists", "exp", "fact",
        "fixed", "font", "forall", "fourier", "frac", "from", "func", "ge", "geslant", "gg", "grave", "gt", "hadd", "harpoon",
        "hat", "hbar", "hex", "iiint", "iint", "im", "in", "infinity", "infty", "int", "intd", "intersection", "it", "ital",
        "italic", "lambdabar", "langle", "laplace", "lbrace", "lceil", "ldbracket", "ldline", "le", "left", "leftarrow",
        "leslant", "lfloor", "lim", "liminf", "limsup", "lint", "ll", "lline", "llint", "lllint", "ln", "log", "lrline",
        "lrdline", "lsub", "lsup", "lt", "maj", "matrix", "minusplus", "mline", "nabla", "nbold", "ndivides", "neg", "neq",
        "newline", "ni", "nitalic", "none", "nospace", "notexists", "notin", "nprec", "nroot", "nsubset", "nsubseteq",
        "nsucc", "nsupset", "nsupseteq", "odivide", "odot", "ominus", "oper", "oplus", "or", "ortho", "otimes", "over",
        "overbrace", "overline", "overstrike", "owns", "parallel", "partial", "phantom", "plusminus", "prec", "preccurlyeq",
        "precsim", "prod", "prop", "rangle", "rbrace", "rceil", "rdbracket", "rdline", "re", "rfloor", "right",
        "rightarrow", "rline", "rsub", "rsup", "sans", "serif", "setc", "setminus", "setn", "setq", "setquotient", "setr",
        "setz", "sim", "simeq", "sin", "sinh", "size", "slash", "sqrt", "stack", "sub", "subset", "subseteq", "succ",
        "succcurlyeq", "succsim", "sum", "sup", "supset", "supseteq", "tan", "tanh", "tilde", "times", "to", "toward",
        "transl", "transr", "underbrace", "underline", "union", "uoper", "uparrow", "vec", "widebslash", "wideharpoon",
        "widehat", "wideslash", "widetilde", "widevec", "wp",
    ]
    /// Characters that LibreOffice's tokenizer reads as syntax.
    static let reserved: Set<Character> = ["<", ">", "%", "[", "\\", "]", "^", "`", "{", "|", "}", "~", "#", "&", "(", ")",
                                           "*", "+", "-", ".", "/", "=", "\"", "_", "'", "!", ",", ";", ":"]
    /// Characters that LibreOffice reads as an ordinary character although they are in ``reserved``'s neighbourhood.
    static let plainPunctuation: Set<Character> = [",", ";", ":", "!", "'", "."]

    // MARK: Writing

    /// A formula or argument: items with the operators between them.
    static func expression(_ node: ODFNode) -> String {
        if case .row(let items) = node { return row(items) }
        return row([node])
    }

    /// Items of a row. A relation or binary operator without an item on one
    /// side gets the empty group `{}` there, as LibreOffice writes `{} = b`
    /// in an alignment; + and − without a left operand are signs.
    static func row(_ items: [ODFNode]) -> String {
        var parts: [String] = []
        var lastWasOperand = false
        var lastWasInfix = false
        for item in items {
            if let keyword = infix(item) {
                if !lastWasOperand {
                    if case .symbol(_, .binary) = item, unary.contains(keyword) {
                        parts.append(keyword)
                        lastWasOperand = false
                        lastWasInfix = true
                        continue
                    }
                    parts.append("{}")
                }
                parts.append(keyword)
                lastWasOperand = false
                lastWasInfix = true
                continue
            }
            let text = term(item)
            if text.isEmpty { continue }
            parts.append(text)
            lastWasOperand = true
            lastWasInfix = false
        }
        if lastWasInfix { parts.append("{}") }
        return parts.joined(separator: " ")
    }

    /// The keyword of an operator that LibreOffice places between two operands.
    static func infix(_ node: ODFNode) -> String? {
        guard case .symbol(let character, let role) = node else { return nil }
        switch role {
        case .relation: return relations[character]
        case .binary: return binaries[character]
        default: return nil
        }
    }

    /// One operand: a single token, or a braced group.
    static func term(_ node: ODFNode) -> String {
        switch node {
        case .identifier(let text, let variant):
            let token = word(text)
            switch variant {
            case .automatic: return token
            case .upright: return "nitalic " + token
            case .italic: return text.unicodeScalars.count == 1 && text.unicodeScalars.allSatisfy(\.isASCII) ? token : "ital " + token
            case .bold: return "bold " + token
            case .boldItalic: return "ital bold " + token
            }
        case .number(let digits):
            return digits.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }) && digits.first?.isNumber == true
                ? digits : quoted(digits)
        case .symbol(let character, let role):
            if let keyword = relations[character] ?? binaries[character], role == .relation || role == .binary {
                return "{{} " + keyword + " {}}"
            }
            if let escaped = singleDelimiters[character], role == .open || role == .close || character == "|" || character == "\u{2016}" {
                return escaped
            }
            if character.count == 1, let first = character.first, Self.isPlainCharacter(first) { return character }
            return quoted(character)
        case .text(let text, let style):
            guard !text.isEmpty else { return "" }
            var prefix = ""
            switch style.family {
            case .serif: break
            case .sans: prefix += "font sans "
            case .monospace: prefix += "font fixed "
            }
            if style.bold { prefix += "bold " }
            if style.italic { prefix += "ital " }
            return prefix + quoted(text)
        case .row(let items):
            if items.isEmpty { return "" }
            if items.count == 1 { return term(items[0]) }
            return "{" + row(items) + "}"
        case .fraction(let numerator, let denominator, let bar):
            return bar ? "{" + group(numerator) + " over " + group(denominator) + "}"
                : "binom " + group(numerator) + " " + group(denominator)
        case .root(let radicand, let index):
            if let index { return "nroot " + group(index) + " " + group(radicand) }
            return "sqrt " + group(radicand)
        case .scripts(let base, let sub, let sup, let limits):
            return "{" + group(base) + scripts(sub, sup, limits: limits) + "}"
        case .prescripts(let base, let sub, let sup):
            var out = "{" + group(base)
            if let sub { out += " lsub " + group(sub) }
            if let sup { out += " lsup " + group(sup) }
            return out + "}"
        case .largeOperator(let character, let sub, let sup, let limits, let operand):
            var out = "{" + (largeOperators[character] ?? "oper " + character)
            if limits {
                if let sub { out += " from " + group(sub) }
                if let sup { out += " to " + group(sup) }
            } else {
                if let sub { out += " _ " + group(sub) }
                if let sup { out += " ^ " + group(sup) }
            }
            return out + " " + group(operand ?? .empty) + "}"
        case .function(let name, let sub, let sup, let limits, let operand):
            var out = "{" + functionName(name) + scripts(sub, sup, limits: limits) + "}"
            if let operand, !operand.isEmpty { out = "{" + out + " " + expression(operand) + "}" }
            return out
        case .fence(let open, let close, let segments, let separator):
            var out = "left " + (fenceKeyword(open.character, left: true) ?? "none")
            if fenceKeyword(open.character, left: true) == nil { out += " " + term(.symbol(open.character, .ordinary)) }
            for (index, segment) in segments.enumerated() {
                if index > 0, let separator {
                    if separator.character == "|" || separator.character == "\u{2223}" { out += " mline" }
                    else { out += " " + term(.symbol(separator.character, .ordinary)) }
                }
                let content = expression(segment)
                out += " " + (content.isEmpty ? "{}" : "{" + content + "}")
            }
            if segments.isEmpty { out += " {}" }
            if fenceKeyword(close.character, left: false) == nil { out += " " + term(.symbol(close.character, .ordinary)) }
            return out + " right " + (fenceKeyword(close.character, left: false) ?? "none")
        case .table(let rows, let alignments, _):
            let columns = max(1, rows.map(\.count).max() ?? 1)
            let body = rows.map { row -> String in
                (0..<columns).map { index -> String in
                    let cell = index < row.count ? row[index] : .empty
                    let alignment = index < alignments.count ? alignments[index] : .center
                    let keyword = switch alignment { case .left: "alignl"; case .center: "alignc"; case .right: "alignr" }
                    return keyword + " " + group(cell)
                }.joined(separator: " # ")
            }.joined(separator: " ## ")
            return "matrix{" + (body.isEmpty ? "{}" : body) + "}"
        case .accent(let base, let accent):
            return "{" + accentKeyword(accent) + " " + group(base) + "}"
        case .brace(let base, let above, let label):
            return "{" + group(base) + (above ? " overbrace " : " underbrace ") + group(label ?? .empty) + "}"
        case .stacked(let base, let mark, let above):
            return "{" + group(base) + (above ? " csup " : " csub ") + term(.symbol(mark, .ordinary)) + "}"
        case .color(let body, let color):
            // `color hex` lexes digits first, so 9E034E would read as a number; rgb is unambiguous.
            return "{color rgb \(color.red) \(color.green) \(color.blue) " + group(body) + "}"
        case .background(let body, _), .enclose(let body, _):
            return group(body)
        case .size(let body, let factor):
            return "{size *" + ODFXML.number(factor) + " " + group(body) + "}"
        case .phantom(let body):
            return "{phantom " + group(body) + "}"
        case .space(let em):
            let characters = spaceCharacters(em)
            return characters.isEmpty ? "" : quoted(characters)
        }
    }

    /// An argument in braces.
    static func group(_ node: ODFNode) -> String {
        let content = expression(node)
        return "{" + content + "}"
    }

    static func scripts(_ sub: ODFNode?, _ sup: ODFNode?, limits: Bool) -> String {
        var out = ""
        if let sub { out += (limits ? " csub " : " _ ") + group(sub) }
        if let sup { out += (limits ? " csup " : " ^ ") + group(sup) }
        return out
    }

    /// A named operator: `func` before each word of letters; anything else in quotes.
    static func functionName(_ name: String) -> String {
        var parts: [String] = []
        var word = ""
        func flush() {
            guard !word.isEmpty else { return }
            // `func` reads the next word as a name even when it spells a keyword.
            if word.allSatisfy({ $0.isASCII && $0.isLetter }) {
                parts.append("func " + word)
            } else {
                parts.append("nitalic " + quoted(word))
            }
            word = ""
        }
        for character in name {
            if character.isWhitespace {
                flush()
                parts.append(quoted(String(character)))
            } else {
                word.append(character)
            }
        }
        flush()
        return parts.isEmpty ? "{}" : parts.joined(separator: " ")
    }

    /// An identifier: letters that spell no keyword as they are, anything else quoted.
    static func word(_ text: String) -> String {
        if text.count == 1, let character = text.first, isPlainCharacter(character) { return text }
        if text.allSatisfy(\.isLetter) && !keywords.contains(text.lowercased()) { return text }
        return quoted(text)
    }

    /// Whether a character can stand on its own without quotes.
    static func isPlainCharacter(_ character: Character) -> Bool {
        if plainPunctuation.contains(character) { return true }
        // A combining mark does not hide a reserved base character from the lexer.
        if let base = character.unicodeScalars.first, reserved.contains(Character(base)) { return false }
        if character.isWhitespace { return false }
        if character.isASCII { return character.isLetter || character.isNumber || "?@$".contains(character) }
        return !character.unicodeScalars.contains { $0.properties.generalCategory == .control || $0.properties.isWhitespace }
    }

    /// Text in double quotes; a quote inside is escaped as LibreOffice reads it.
    /// LibreOffice reads `\"` as an escaped quote and keeps every other backslash, so a
    /// backslash right before a quote, or before the closing one, gets a word joiner
    /// (U+2060, invisible and without width) behind it.
    static func quoted(_ text: String) -> String {
        var out = "\""
        for character in text {
            if character == "\"" {
                if out.last == "\\" { out += "\u{2060}" }
                out += "\\\""
            } else if character == "\n" || character == "\r" || character == "\t" {
                out += " "
            } else {
                out.append(character)
            }
        }
        if out.last == "\\" { out += "\u{2060}" }
        return out + "\""
    }

    // MARK: Space

    /// Unicode spaces for TeX's named spaces, in em.
    static let spaces: [(em: Double, character: String)] = [
        (1.0 / 6, "\u{2009}"), (2.0 / 9, "\u{205F}"), (5.0 / 18, "\u{2004}"), (1, "\u{2003}"), (2, "\u{2003}\u{2003}"),
        (0.5, "\u{2002}"), (1.0 / 3, "\u{2004}"), (0.25, "\u{2005}"),
    ]

    /// Whether a space has a Unicode space of its exact width.
    static func isExactSpace(_ em: Double) -> Bool {
        abs(em) < 0.0001 || spaces.contains { abs($0.em - em) < 0.0001 }
    }

    /// The Unicode spaces closest to a width in em.
    static func spaceCharacters(_ em: Double) -> String {
        if em < 0.0001 { return "" }
        if let exact = spaces.first(where: { abs($0.em - em) < 0.0001 }) { return exact.character }
        var remaining = em
        var text = ""
        while remaining >= 1 - 0.0001 { text += "\u{2003}"; remaining -= 1 }
        if remaining > 1.0 / 12, let nearest = spaces.filter({ $0.em < 1 }).min(by: { abs($0.em - remaining) < abs($1.em - remaining) }) {
            text += nearest.character
        }
        return text
    }
}
