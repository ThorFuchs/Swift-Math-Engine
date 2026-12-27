// Port of the patterns of KaTeX's contrib/mhchem/mhchem.js; see the notice in Mhchem.swift.

typealias MhchemText = ArraySlice<Unicode.Scalar>

/// What a pattern found at the start of the input: its one or more captured
/// texts, and what follows the match.
struct MhchemMatch {
    let texts: [MhchemText]
    let rest: MhchemText
    var text: MhchemText { texts.first ?? [] }
    var second: MhchemText { texts.count > 1 ? texts[1] : [] }
}

/// mhchem's named patterns. Each comment holds the name or the regular
/// expression of mhchem.js that the case ports.
enum MhchemPattern {
    case empty // ^$
    case any // 'else', 'else2': ^.
    case space // ^\s
    case spaceBeforeCapital // 'space A': ^\s(?=[A-Z\\$])
    case lastSpace // 'space$'
    case lowercase // 'a-z'
    case x
    case lastX // 'x$'
    case lastI // 'i$'
    case letters // Latin and Greek letters, ? and @, and Greek commands
    case greek // '\\greek'
    case digits
    case number // '-9.,9'
    case numberWithLeadingDigit // '-9.,9 no missing 0'
    case scientificNumber // '(-)(9.,9)(e)(99)'
    case power // '(-)(9)^(-9)'
    case stateOfAggregation // 'state of aggregation $'
    case subscriptStateOfAggregation // '_{(state of aggregation)}$'
    case open // '{[('
    case close // ')]}'
    case commaAndSpace // ', '
    case comma // ','
    case dot // '.'
    case dotAndSpace // '. '
    case ellipsis // '...'
    case starAndSpace // '* '
    case superscriptGroup // '^{(...)}'
    case superscriptMath // '^($...$)'
    case superscriptCharacter // '^a'
    case superscriptCommand2 // '^\\x{}{}'
    case superscriptCommand1 // '^\\x{}'
    case superscriptCommand // '^\\x'
    case superscriptInteger // '^(-1)'
    case prime // '\''
    case subscriptGroup // '_{(...)}'
    case subscriptMath // '_($...$)'
    case subscriptCharacter // '_9'
    case subscriptCommand2 // '_\\x{}{}'
    case subscriptCommand1 // '_\\x{}'
    case subscriptCommand // '_\\x'
    case strayScript // '^_'
    case emptyGroup // '{}'
    case group // '{...}'
    case groupContent // '{(...)}'
    case math // '$...$'
    case groupedMathContent // '${(...)}$'
    case mathContent // '$(...)$'
    case comparison // '=<>'
    case hash // '#'
    case plus // '+'
    case finalMinus // '-$'
    case minusBeforeDigit // '-9'
    case orbitalOverlap // '- orbital overlap'
    case minus // '-'
    case plusMinus // 'pm-operator'
    case mathOperator // 'operator'
    case arrowUpDown
    case bond // '\\bond{(...)}'
    case arrow // '->'
    case arrowTextType // 'CMT'
    case bracketContent // '[(...)]'
    case firstLevelEscape // '1st-level escape'
    case spacingCommand // '\\,'
    case command2 // '\\x{}{}'
    case command1 // '\\x{}'
    case circa // '\\ca'
    case command // '\\x'
    case orbital
    case others // [/~|]
    case fraction // '\\frac{(...)}'
    case overset // '\\overset{(...)}'
    case underset // '\\underset{(...)}'
    case underbrace // '\\underbrace{(...)}'
    case colorSwitch // '\\color{(...)}0'
    case colorGroup // '\\color{(...)}{(...)}1'
    case colorCommandGroup // '\\color(...){(...)}2'
    case nested // '\\ce{(...)}'
    case oxidation // 'oxidation$'
    case scriptOxidation // 'd-oxidation$'
    case romanNumeral
    case simpleFraction // '1/2$'
    case amount // 'amount', 'amount2'
    case krogerVinkLetters // '(KV letters),'
    case formula // 'formula$'
    case uprightEntity
    case slash // '/'
    case doubleSlash // '//'
    case times // '*'
}

/// A position in the input that reads ahead without leaving its bounds.
private struct MhchemCursor {
    let input: MhchemText
    var index: Int
    init(_ input: MhchemText) { self.input = input; index = input.startIndex }

    var next: Unicode.Scalar? { index < input.endIndex ? input[index] : nil }
    var atEnd: Bool { index >= input.endIndex }
    var consumed: MhchemText { input[input.startIndex..<index] }
    var rest: MhchemText { input[index...] }

    mutating func eat(_ literal: String) -> Bool {
        var at = index
        for scalar in literal.unicodeScalars {
            guard at < input.endIndex, input[at] == scalar else { return false }
            at += 1
        }
        index = at
        return true
    }
    /// The first of the literals that fits, in the order of the regular expression.
    mutating func eat(any literals: [String]) -> Bool { literals.contains { eat($0) } }
    mutating func eat(_ accept: (Unicode.Scalar) -> Bool) -> Bool {
        guard let scalar = next, accept(scalar) else { return false }
        index += 1
        return true
    }
    @discardableResult
    mutating func run(_ accept: (Unicode.Scalar) -> Bool, atMost limit: Int = .max) -> Int {
        let start = index
        while index - start < limit, let scalar = next, accept(scalar) { index += 1 }
        return index - start
    }
    func at(_ accept: (Unicode.Scalar) -> Bool) -> Bool { next.map(accept) ?? false }
    func atEnd(or accept: (Unicode.Scalar) -> Bool) -> Bool { next.map(accept) ?? true }
}

private func isDigit(_ s: Unicode.Scalar) -> Bool { ("0"..."9").contains(s) }
private func isLower(_ s: Unicode.Scalar) -> Bool { ("a"..."z").contains(s) }
private func isUpper(_ s: Unicode.Scalar) -> Bool { ("A"..."Z").contains(s) }
private func isLetter(_ s: Unicode.Scalar) -> Bool { isLower(s) || isUpper(s) }
private func isSign(_ s: Unicode.Scalar) -> Bool { s == "+" || s == "-" }
private func isDecimalMark(_ s: Unicode.Scalar) -> Bool { s == "," || s == "." }
private func isRoman(_ s: Unicode.Scalar) -> Bool { s == "I" || s == "V" || s == "X" }
private func isLowerGreek(_ s: Unicode.Scalar) -> Bool { ("\u{3B1}"..."\u{3C9}").contains(s) }
private func isUpperGreek(_ s: Unicode.Scalar) -> Bool { ("\u{391}"..."\u{3A9}").contains(s) }
/// JavaScript's \s.
private func isSpace(_ s: Unicode.Scalar) -> Bool { s == "\u{FEFF}" || s != "\u{85}" && s.properties.isWhitespace }
/// [\s,;\)\]\}]: what may end a phrase.
private func isPhraseEnd(_ s: Unicode.Scalar) -> Bool { isSpace(s) || s == "," || s == ";" || s == ")" || s == "]" || s == "}" }

extension MhchemPattern {
    private static let lowerGreekNames: Set<String> = [
        "alpha", "beta", "gamma", "delta", "epsilon", "zeta", "eta", "theta", "iota", "kappa", "lambda", "mu", "nu",
        "xi", "omicron", "pi", "rho", "sigma", "tau", "upsilon", "phi", "chi", "psi", "omega"]
    private static let greekNames = lowerGreekNames.union([
        "Gamma", "Delta", "Theta", "Lambda", "Xi", "Pi", "Sigma", "Upsilon", "Phi", "Psi", "Omega"])

    /// \name for one of the names, up to the end of the control word.
    private static func eatGreek(_ cursor: inout MhchemCursor, names: Set<String>) -> Bool {
        var at = cursor
        guard at.eat("\\") else { return false }
        let start = at.index
        guard at.run(isLetter, atMost: 8) > 0, !at.at(isLetter) else { return false }
        var name = String.UnicodeScalarView()
        name.append(contentsOf: at.input[start..<at.index])
        guard names.contains(String(name)) else { return false }
        cursor = at
        return true
    }
    /// \\(?:alpha|…)(?:\s+|\{\}|(?![a-zA-Z]))
    private static func eatGreekCommand(_ cursor: inout MhchemCursor) -> Bool {
        guard eatGreek(&cursor, names: greekNames) else { return false }
        if cursor.run(isSpace) == 0 { _ = cursor.eat("{}") }
        return true
    }
    /// \\[a-zA-Z]+
    private static func eatCommand(_ cursor: inout MhchemCursor) -> Bool {
        var at = cursor
        guard at.eat("\\"), at.run(isLetter) > 0 else { return false }
        cursor = at
        return true
    }
    /// [0-9]+(?:[,.][0-9]+)?|[0-9]*(?:\.[0-9]+)
    private static func eatNumber(_ cursor: inout MhchemCursor) -> Bool {
        if cursor.run(isDigit) > 0 {
            var fraction = cursor
            if fraction.eat(isDecimalMark), fraction.run(isDigit) > 0 { cursor = fraction }
            return true
        }
        var at = cursor
        guard at.eat("."), at.run(isDigit) > 0 else { return false }
        cursor = at
        return true
    }
    /// \+\-|\+\/\-|\+|\-|\\pm\s?
    private static func eatNumberSign(_ cursor: inout MhchemCursor) {
        if cursor.eat(any: ["+-", "+/-", "+", "-"]) { return }
        if cursor.eat("\\pm") { _ = cursor.eat(isSpace) }
    }
    /// [+\-]?[0-9]+|\{[+\-]?[0-9]+\}
    private static func eatExponent(_ cursor: inout MhchemCursor) -> Bool {
        var at = cursor
        let braced = at.eat("{")
        _ = at.eat(isSign)
        guard at.run(isDigit) > 0, !braced || at.eat("}") else { return false }
        cursor = at
        return true
    }
    /// $[a-z]$|[a-z]
    private static func eatVariable(_ cursor: inout MhchemCursor) -> Bool {
        var at = cursor
        let math = at.eat("$")
        guard at.eat(isLower), !math || at.eat("$") else { return false }
        cursor = at
        return true
    }

    /// The match at the start of the input, or nil. `work` counts the scalars
    /// looked at beyond the pattern's own length.
    func match(_ input: MhchemText, work: inout Int) throws(MhchemError) -> MhchemMatch? {
        var c = MhchemCursor(input)
        /// The whole match is the result.
        func whole(_ matched: Bool) -> MhchemMatch? {
            matched ? MhchemMatch(texts: [c.consumed], rest: c.rest) : nil
        }
        /// The first group, which ends at `end`, is the result.
        func captured(from start: Int, to end: Int) -> MhchemMatch {
            MhchemMatch(texts: [input[start..<end]], rest: c.rest)
        }
        func groups(_ before: String, _ open: MhchemDelimiter, _ close: MhchemDelimiter, keep: Bool = false) throws(MhchemError) -> MhchemMatch? {
            try Self.groups(input, before: before, open: open, close: close, keep: keep, work: &work)
        }
        /// Two groups, joined into one text when `combine` is set.
        func pair(_ before: String, _ open: MhchemDelimiter, _ close: MhchemDelimiter, keep: Bool = false,
                  combine: Bool = false) throws(MhchemError) -> MhchemMatch? {
            guard let first = try groups(before, open, close, keep: keep),
                  let second = try Self.groups(first.rest, before: combine ? "" : "{", open: .literal(combine ? "{" : ""),
                                               close: .literal("}"), keep: combine, work: &work) else { return nil }
            return MhchemMatch(texts: combine ? [first.text + second.text] : [first.text, second.text], rest: second.rest)
        }

        switch self {
        case .empty: return whole(input.isEmpty)
        case .any: return whole(c.eat { _ in true })
        case .space: return whole(c.eat(isSpace))
        case .spaceBeforeCapital: return whole(c.eat(isSpace) && c.at { isUpper($0) || $0 == "\\" || $0 == "$" })
        case .lastSpace: return whole(c.eat(isSpace) && c.atEnd)
        case .lowercase: return whole(c.eat(isLower))
        case .x: return whole(c.eat("x"))
        case .lastX: return whole(c.eat("x") && c.atEnd)
        case .lastI: return whole(c.eat("i") && c.atEnd)
        case .letters:
            while c.eat({ isLetter($0) || isLowerGreek($0) || isUpperGreek($0) || $0 == "?" || $0 == "@" })
                || Self.eatGreekCommand(&c) {}
            return whole(!c.consumed.isEmpty)
        case .greek: return whole(Self.eatGreekCommand(&c))
        case .digits: return whole(c.run(isDigit) > 0)
        case .number:
            _ = c.eat(isSign)
            return whole(Self.eatNumber(&c))
        case .numberWithLeadingDigit:
            _ = c.eat(isSign)
            return whole(c.at(isDigit) && Self.eatNumber(&c))
        case .scientificNumber: return Self.scientificNumber(input)
        case .power:
            Self.eatNumberSign(&c)
            let sign = c.consumed, start = c.index
            _ = Self.eatNumber(&c)
            let number = input[start..<c.index]
            guard c.eat("^") else { return nil }
            let exponent = c.index
            guard Self.eatExponent(&c) else { return nil }
            return MhchemMatch(texts: [sign, number, input[exponent..<c.index]], rest: c.rest)
        case .stateOfAggregation:
            // (aq), (aq,$\infty$), (aq, sat) at the end of a phrase, or a crystal system ($o$), (\ca$c$).
            if let state = try Self.aggregation(input, work: &work) { return state }
            guard c.eat("(") else { return nil }
            if c.eat("\\ca") { _ = c.eat(isSpace) }
            return whole(c.eat("$") && c.eat { "amothc".unicodeScalars.contains($0) } && c.eat("$)"))
        case .subscriptStateOfAggregation:
            guard c.eat("_{") else { return nil }
            let start = c.index
            guard c.eat("("), (1...3).contains(c.run(isLower)), c.eat(")") else { return nil }
            let end = c.index
            return c.eat("}") ? captured(from: start, to: end) : nil
        case .open: return whole(c.eat(any: ["\\{", "[", "("]))
        case .close: return whole(c.eat(any: [")", "]", "\\}"]))
        case .commaAndSpace:
            guard c.eat(any: [",", ";"]) else { return nil }
            c.run(isSpace)
            return whole(true)
        case .comma: return whole(c.eat(any: [",", ";"]))
        case .dot: return whole(c.eat("."))
        case .dotAndSpace, .starAndSpace:
            guard self == .starAndSpace ? c.eat("*") : c.eat(any: [".", "\u{22C5}", "\u{B7}", "\u{2022}"]) else { return nil }
            let end = c.index
            c.run(isSpace)
            return captured(from: input.startIndex, to: end)
        case .ellipsis: return whole(c.eat("...") && c.atEnd { $0 != "." })
        case .superscriptGroup: return try groups("^{", .literal(""), .literal("}"))
        case .superscriptMath: return try groups("^", .literal("$"), .literal("$"), keep: true)
        case .superscriptCharacter, .subscriptCharacter:
            // \^([0-9]+|[^\\_]) and _([+\-]?[0-9]+|[^\\])
            let isSuperscript = self == .superscriptCharacter
            guard c.eat(isSuperscript ? "^" : "_") else { return nil }
            let start = c.index
            var digits = c
            if !isSuperscript { _ = digits.eat(isSign) }
            if digits.run(isDigit) > 0 { c = digits }
            else if !c.eat({ $0 != "\\" && !(isSuperscript && $0 == "_") }) { return nil }
            return captured(from: start, to: c.index)
        case .superscriptCommand2: return try pair("^", .command, .literal("}"), keep: true, combine: true)
        case .superscriptCommand1: return try groups("^", .command, .literal("}"), keep: true)
        case .superscriptCommand, .subscriptCommand:
            guard c.eat(self == .superscriptCommand ? "^" : "_") else { return nil }
            let start = c.index
            guard Self.eatCommand(&c) else { return nil }
            let end = c.index
            c.run(isSpace)
            return captured(from: start, to: end)
        case .superscriptInteger:
            guard c.eat("^") else { return nil }
            let start = c.index
            _ = c.eat("-")
            return c.run(isDigit) > 0 ? captured(from: start, to: c.index) : nil
        case .prime: return whole(c.eat("'"))
        case .subscriptGroup: return try groups("_{", .literal(""), .literal("}"))
        case .subscriptMath: return try groups("_", .literal("$"), .literal("$"), keep: true)
        case .subscriptCommand2: return try pair("_", .command, .literal("}"), keep: true, combine: true)
        case .subscriptCommand1: return try groups("_", .command, .literal("}"), keep: true)
        case .strayScript:
            // \^(?=_)|_(?=\^)|[\^_]$
            if c.eat("^") { return whole(c.atEnd { $0 == "_" }) }
            return whole(c.eat("_") && c.atEnd { $0 == "^" })
        case .emptyGroup: return whole(c.eat("{}"))
        case .group: return try groups("", .literal("{"), .literal("}"), keep: true)
        case .groupContent: return try groups("{", .literal(""), .literal("}"))
        case .math: return try groups("", .literal("$"), .literal("$"), keep: true)
        case .groupedMathContent: return try groups("${", .literal(""), .literal("}$"))
        case .mathContent: return try groups("$", .literal(""), .literal("$"))
        case .comparison: return whole(c.eat { $0 == "=" || $0 == "<" || $0 == ">" })
        case .hash: return whole(c.eat(any: ["#", "\u{2261}"]))
        case .plus: return whole(c.eat("+"))
        case .finalMinus:
            // -(?=[\s_},;\]/]|$|\([a-z]+\))
            guard c.eat("-") else { return nil }
            if c.atEnd(or: { isSpace($0) || "_},;]/".unicodeScalars.contains($0) }) { return whole(true) }
            var state = c
            return whole(state.eat("(") && state.run(isLower) > 0 && state.eat(")"))
        case .minusBeforeDigit: return whole(c.eat("-") && c.at(isDigit))
        case .orbitalOverlap:
            // -(?=(?:[spd]|sp)(?:$|[\s,;\)\]\}]))
            guard c.eat("-") else { return nil }
            return whole(["s", "p", "d", "sp"].contains { name in
                var orbital = c
                return orbital.eat(name) && orbital.atEnd(or: isPhraseEnd)
            })
        case .minus: return whole(c.eat("-"))
        case .plusMinus: return whole(c.eat(any: ["\\pm", "$\\pm$", "+-", "+/-"]))
        case .mathOperator:
            // \+|(?:[\-=<>]|<<|>>|\\approx|\$\\approx\$)(?=\s|$|-?[0-9])
            if c.eat("+") { return whole(true) }
            for name in ["-", "=", "<", ">", "<<", ">>", "\\approx", "$\\approx$"] {
                var at = c
                guard at.eat(name) else { continue }
                var ahead = at
                if at.atEnd(or: isSpace) { c = at; return whole(true) }
                _ = ahead.eat("-")
                if ahead.at(isDigit) { c = at; return whole(true) }
            }
            return nil
        case .arrowUpDown: return whole(c.eat(any: ["v", "(v)", "^", "(^)"]) && c.atEnd(or: isPhraseEnd))
        case .bond: return try groups("\\bond{", .literal(""), .literal("}"))
        case .arrow:
            return whole(c.eat(any: ["<->", "<-->", "->", "<-", "<=>>", "<<=>", "<=>", "\u{2192}", "\u{27F6}", "\u{21CC}"]))
        case .arrowTextType: return whole(c.eat(any: ["C", "M", "T"]) && c.at { $0 == "[" })
        case .bracketContent: return try groups("[", .literal(""), .literal("]"))
        case .firstLevelEscape:
            guard c.eat(any: ["&", "\\\\", "\\hline"]) else { return nil }
            let end = c.index
            c.run(isSpace)
            return captured(from: input.startIndex, to: end)
        case .spacingCommand: return whole(c.eat(any: ["\\,", "\\ ", "\\;", "\\:"]))
        case .command2: return try pair("", .command, .literal("}"), keep: true, combine: true)
        case .command1: return try groups("", .command, .literal("}"), keep: true)
        case .circa:
            guard c.eat("\\ca") else { return nil }
            return whole(c.run(isSpace) > 0 || !c.at(isLetter))
        case .command:
            if Self.eatCommand(&c) { c.run(isSpace); return whole(true) }
            return whole(c.eat(any: ["\\_", "\\&", "\\{", "\\}", "\\%"]))
        case .orbital:
            // (?:[0-9]{1,2}[spdfgh]|[0-9]{0,2}sp)(?=$|[^a-zA-Z])
            let count = c.run(isDigit, atMost: 2)
            var plain = c
            if count > 0, plain.eat({ "spdfgh".unicodeScalars.contains($0) }), !plain.at(isLetter) { c = plain; return whole(true) }
            return whole(c.eat("sp") && !c.at(isLetter))
        case .others: return whole(c.eat(any: ["/", "~", "|"]))
        case .fraction: return try pair("\\frac{", .literal(""), .literal("}"))
        case .overset: return try pair("\\overset{", .literal(""), .literal("}"))
        case .underset: return try pair("\\underset{", .literal(""), .literal("}"))
        case .underbrace: return try pair("\\underbrace{", .literal(""), .literal("}_"))
        case .colorSwitch: return try groups("\\color{", .literal(""), .literal("}"))
        case .colorGroup: return try pair("\\color{", .literal(""), .literal("}"))
        case .colorCommandGroup: return try pair("\\color", .literal("\\"), .beforeBrace)
        case .nested: return try groups("\\ce{", .literal(""), .literal("}"))
        case .oxidation, .scriptOxidation:
            // [+-][IVX]+ or, in a script, [+-]?\s?[IVX]+; or \pm\s*0 or $\pm$\s*0; to the end
            if c.eat(any: ["\\pm", "$\\pm$"]) { c.run(isSpace); return whole(c.eat("0") && c.atEnd) }
            let signed = c.eat(isSign)
            if self == .scriptOxidation { _ = c.eat(isSpace) } else if !signed { return nil }
            return whole(c.run(isRoman) > 0 && c.atEnd)
        case .romanNumeral: return whole(c.run(isRoman) > 0)
        case .simpleFraction:
            // [+\-]?(?:[0-9]+|\$[a-z]\$|[a-z])\/[0-9]+(?:\$[a-z]\$|[a-z])?$
            _ = c.eat(isSign)
            guard c.run(isDigit) > 0 || Self.eatVariable(&c), c.eat("/"), c.run(isDigit) > 0 else { return nil }
            _ = Self.eatVariable(&c)
            return whole(c.atEnd)
        case .amount:
            if Self.eatAmount(&c) { return whole(true) }
            guard let math = try groups("", .literal("$"), .literal("$"), keep: true), Self.isMathAmount(math.text) else { return nil }
            return math
        case .krogerVinkLetters:
            // (?:[A-Z][a-z]{0,2}|i)(?=,)
            if !c.eat("i") { guard c.eat(isUpper) else { return nil }; c.run(isLower, atMost: 2) }
            return whole(c.at { $0 == "," })
        case .formula:
            work += input.count
            return Self.isFormula(input) ? MhchemMatch(texts: [input], rest: []) : nil
        case .uprightEntity:
            return whole(c.eat(any: ["pH", "pOH", "pC", "pK", "iPr", "iBu"]) && !c.at(isLetter))
        case .slash, .doubleSlash:
            c.run(isSpace)
            let start = c.index
            guard c.eat(self == .slash ? "/" : "//") else { return nil }
            let end = c.index
            c.run(isSpace)
            return captured(from: start, to: end)
        case .times:
            c.run(isSpace)
            guard c.eat(any: ["*", "."]) else { return nil }
            c.run(isSpace)
            return whole(true)
        }
    }

    /// '(-)(9.,9)(e)(99)': the sign, the number, its uncertainty in
    /// parentheses, the exponent's mark, that mark's times sign, the exponent.
    private static func scientificNumber(_ input: MhchemText) -> MhchemMatch? {
        var c = MhchemCursor(input)
        var texts: [MhchemText] = []
        eatNumberSign(&c)
        texts.append(c.consumed)
        var start = c.index
        _ = eatNumber(&c)
        texts.append(input[start..<c.index])
        start = c.index
        var parenthesis = c
        if parenthesis.eat("("), eatNumber(&parenthesis), parenthesis.eat(")") { c = parenthesis }
        texts.append(input[start..<c.index])
        // (?:([eE]|\s*(\*|x|\\times|×)\s*10\^)([+\-]?[0-9]+|\{[+\-]?[0-9]+\}))?
        start = c.index
        var power = c, times: MhchemText = [], isPower = power.eat(any: ["e", "E"])
        if !isPower {
            power.run(isSpace)
            let sign = power.index
            if power.eat(any: ["*", "x", "\\times", "\u{D7}"]) {
                times = input[sign..<power.index]
                power.run(isSpace)
                isPower = power.eat("10^")
            }
        }
        let exponent = power.index
        if isPower, eatExponent(&power) {
            texts += [input[start..<exponent], times, input[exponent..<power.index]]
            c = power
        }
        return c.consumed.isEmpty ? nil : MhchemMatch(texts: texts, rest: c.rest)
    }

    private static func aggregation(_ input: MhchemText, work: inout Int) throws(MhchemError) -> MhchemMatch? {
        var c = MhchemCursor(input)
        // ^\([a-z]{1,3}(?=[\),])
        guard c.eat("("), (1...3).contains(c.run(isLower)), c.at({ $0 == ")" || $0 == "," }),
              let end = try closing(input, from: c.index, .literal(")"), work: &work) else { return nil }
        guard MhchemCursor(input[end.upperBound...]).atEnd(or: isPhraseEnd) else { return nil }
        return MhchemMatch(texts: [input[..<end.upperBound]], rest: input[end.upperBound...])
    }

    /// The regular expression of 'amount': 2, 0.5, (1/2), -2, n/2, + …
    private static func eatAmount(_ cursor: inout MhchemCursor) -> Bool {
        func isBeforeCapital(_ cursor: MhchemCursor) -> Bool {
            var at = cursor
            at.run(isSpace)
            return at.at(isUpper)
        }
        func number(_ cursor: inout MhchemCursor) -> Bool {
            var at = cursor
            if at.eat("(") {
                _ = at.eat(isSign)
                if at.run(isDigit) > 0, at.eat("/"), at.run(isDigit) > 0, at.eat(")") { cursor = at; return true }
                return false
            }
            _ = at.eat(isSign)
            var fraction = at
            if fraction.run(isDigit) > 0 || eatVariable(&fraction), fraction.eat("/"), fraction.run(isDigit) > 0 {
                cursor = fraction; return true
            }
            if eatNumber(&at) { cursor = at; return true }
            return false
        }
        var at = cursor
        if number(&at) {
            var variable = at
            if variable.eat(isLower), isBeforeCapital(variable) { at = variable }
            cursor = at
            return true
        }
        at = cursor
        _ = at.eat(isSign)
        if at.eat(isLower), isBeforeCapital(at) { cursor = at; return true }
        at = cursor
        if at.eat("+"), !at.at(isSpace) { cursor = at; return true }
        return false
    }

    /// $2n-1$, $-$: \$(?:\(?[+\-]?(?:[0-9]*[a-z]?[+\-])?[0-9]*[a-z](?:[+\-][0-9]*[a-z]?)?\)?|\+|-)\$
    private static func isMathAmount(_ text: MhchemText) -> Bool {
        guard text.count >= 2 else { return false }
        var body = text.dropFirst().dropLast()
        if body.count == 1, let only = body.first, isSign(only) { return true }
        if body.first == "(" { body = body.dropFirst() }
        if body.last == ")" { body = body.dropLast() }
        func isTerm(_ cursor: MhchemCursor) -> Bool {
            // [0-9]*[a-z](?:[+\-][0-9]*[a-z]?)? to the end
            var c = cursor
            c.run(isDigit)
            guard c.eat(isLower) else { return false }
            if c.eat(isSign) { c.run(isDigit); _ = c.eat(isLower) }
            return c.atEnd
        }
        func isSum(_ cursor: MhchemCursor) -> Bool {
            var c = cursor
            c.run(isDigit)
            _ = c.eat(isLower)
            return isTerm(cursor) || c.eat(isSign) && isTerm(c)
        }
        let start = MhchemCursor(body)
        var signed = start
        return isSum(start) || signed.eat(isSign) && isSum(signed)
    }

    /// 'formula$': lowercase letters, no two in a row, between numbers and
    /// signs, such as n, 2n+2 or x-1, but not a state of aggregation.
    private static func isFormula(_ input: MhchemText) -> Bool {
        var state = MhchemCursor(input)
        if state.eat("("), state.run(isLower) > 0, state.eat(")"), state.atEnd { return false }
        var letters = 0, afterLetter = false
        for scalar in input {
            if isLower(scalar) {
                if afterLetter { return false }
                letters += 1; afterLetter = true
            } else if isDigit(scalar) || " +-,.()".unicodeScalars.contains(scalar) { afterLetter = false } else { return false }
        }
        return letters > 0
    }

    /// 'one lowercase greek letter $'
    static func isLowerGreekLetter(_ input: MhchemText) -> Bool {
        var c = MhchemCursor(input)
        _ = c.eat("$")
        if !c.eat(isLowerGreek) {
            guard eatGreek(&c, names: lowerGreekNames) else { return false }
            c.run(isSpace)
        }
        _ = c.eat("$")
        if c.run(isSpace) == 0 { _ = c.eat("{}") }
        return c.atEnd
    }
    /// 'one lowercase latin letter $': ^(?:([a-z])(?:$|[^a-zA-Z]))$
    static func isLowerLatinLetter(_ input: MhchemText) -> Bool {
        var c = MhchemCursor(input)
        guard c.eat(isLower) else { return false }
        _ = c.eat { !isLetter($0) }
        return c.atEnd
    }
    /// '$one lowercase latin letter$ $': ^\$(?:([a-z])(?:$|[^a-zA-Z]))\$$, which
    /// wants a character between the letter and the closing dollar sign.
    static func isMathLowerLatinLetter(_ input: MhchemText) -> Bool {
        var c = MhchemCursor(input)
        return c.eat("$") && c.eat(isLower) && c.eat { !isLetter($0) } && c.eat("$") && c.atEnd
    }

    // MARK: Groups

    enum MhchemDelimiter {
        case literal(String)
        case command // ^\\[a-zA-Z]+\{
        case beforeBrace // ^(?=\{)
    }
    private static func length(_ delimiter: MhchemDelimiter, at input: MhchemText) -> Int? {
        var c = MhchemCursor(input)
        switch delimiter {
        case .literal(let text): return c.eat(text) ? c.consumed.count : nil
        case .command: return eatCommand(&c) && c.eat("{") ? c.consumed.count : nil
        case .beforeBrace: return c.at { $0 == "{" } ? 0 : nil
        }
    }
    /// The first closing delimiter outside braces.
    private static func closing(_ input: MhchemText, from start: Int, _ delimiter: MhchemDelimiter,
                                work: inout Int) throws(MhchemError) -> Range<Int>? {
        var braces = 0, index = start
        defer { work += index - start }
        while index < input.endIndex {
            if braces == 0, let length = length(delimiter, at: input[index...]) { return index..<(index + length) }
            if input[index] == "{" { braces += 1 } else if input[index] == "}" {
                guard braces > 0 else { throw .invalid("Extra close brace or missing open brace") }
                braces -= 1
            }
            index += 1
        }
        return nil
    }
    /// mhchem's findObserveGroups for one group: `before` is dropped, the
    /// delimiters are kept in the text when `keep` is set.
    private static func groups(_ input: MhchemText, before: String, open: MhchemDelimiter, close: MhchemDelimiter,
                               keep: Bool, work: inout Int) throws(MhchemError) -> MhchemMatch? {
        var c = MhchemCursor(input)
        guard c.eat(before), let opening = length(open, at: c.rest),
              let end = try closing(input, from: c.index + opening, close, work: &work) else { return nil }
        return MhchemMatch(texts: [input[c.index..<(keep ? end.upperBound : end.lowerBound)]], rest: input[end.upperBound...])
    }
}
