import Foundation

/// A lexer and a forgiving structure pass over TeX source, in UTF-16 offsets.
///
/// The parser that renders stops at the first error. Editing needs structure
/// for text that is half typed, so this pass follows KaTeX's lexer rules and
/// the command table's argument counts, and never fails: a missing brace
/// closes at the end, a missing argument is simply absent.
struct Lexeme: Equatable {
    enum Kind: Equatable {
        case controlWord, controlSymbol, openBrace, closeBrace, openBracket, closeBracket
        case superscript, subscriptMark, alignment, parameter, comment, whitespace, number, letter, other
    }
    let kind: Kind
    let range: Range<Int>
}

struct Lexer {
    let units: [UInt16]

    init(_ source: String) { units = Array(source.utf16) }

    static func isLetter(_ u: UInt16) -> Bool { (u >= 65 && u <= 90) || (u >= 97 && u <= 122) }
    static func isDigit(_ u: UInt16) -> Bool { u >= 48 && u <= 57 }
    static func isSpace(_ u: UInt16) -> Bool { u == 32 || u == 9 || u == 10 || u == 13 }

    func text(_ range: Range<Int>) -> String { String(decoding: units[range], as: UTF16.self) }

    func scan() -> [Lexeme] {
        var out: [Lexeme] = []
        var i = 0
        let n = units.count
        while i < n {
            let start = i
            let u = units[i]
            let kind: Lexeme.Kind
            switch u {
            case 92: // backslash
                i += 1
                if i < n, Self.isLetter(units[i]) || units[i] == 64 {
                    while i < n, Self.isLetter(units[i]) || units[i] == 64 { i += 1 }
                    kind = .controlWord
                } else {
                    if i < n { i += UTF16.isLeadSurrogate(units[i]) && i + 1 < n ? 2 : 1 }
                    kind = .controlSymbol
                }
            case 37: // %
                while i < n, units[i] != 10 { i += 1 }
                kind = .comment
            case 123: i += 1; kind = .openBrace
            case 125: i += 1; kind = .closeBrace
            case 91: i += 1; kind = .openBracket
            case 93: i += 1; kind = .closeBracket
            case 94: i += 1; kind = .superscript
            case 95: i += 1; kind = .subscriptMark
            case 38: i += 1; kind = .alignment
            case 35: // #, #1
                i += 1
                if i < n, Self.isDigit(units[i]) { i += 1 }
                kind = .parameter
            default:
                if Self.isSpace(u) {
                    while i < n, Self.isSpace(units[i]) { i += 1 }
                    kind = .whitespace
                } else if Self.isDigit(u) || (u == 46 && i + 1 < n && Self.isDigit(units[i + 1])) {
                    while i < n, Self.isDigit(units[i]) || units[i] == 46 { i += 1 }
                    kind = .number
                } else if Self.isLetter(u) {
                    i += 1
                    kind = .letter
                } else {
                    i += UTF16.isLeadSurrogate(u) && i + 1 < n ? 2 : 1
                    kind = .other
                }
            }
            out.append(Lexeme(kind: kind, range: start..<i))
        }
        return out
    }
}

/// What the structure pass found.
struct SyntaxTree {
    /// One argument of a command or environment.
    struct Argument {
        /// The command's lexeme index, or the `\begin` lexeme for an environment.
        let owner: Int
        /// The argument's index, optional arguments first.
        let index: Int
        /// The whole argument, braces or brackets included.
        let range: Range<Int>
        /// The inside of the argument, without its braces or brackets.
        let inner: Range<Int>
        let isOptional: Bool
        /// Whether a closing brace or bracket ends it.
        let isClosed: Bool
    }

    /// A `\begin{…}` with its `\end{…}`, when there is one.
    struct EnvironmentSpan {
        let name: String
        let begin: Range<Int>
        let nameRange: Range<Int>
        let end: Range<Int>?
        let endNameRange: Range<Int>?
        var range: Range<Int> { begin.lowerBound..<(end?.upperBound ?? begin.upperBound) }
    }

    /// Two delimiters that belong together: braces, brackets, `\left` and `\right`.
    struct Pair { let open: Range<Int>; let close: Range<Int> }

    var lexemes: [Lexeme] = []
    var arguments: [Argument] = []
    var environments: [EnvironmentSpan] = []
    var pairs: [Pair] = []
    /// Ranges that KaTeX reads in text mode, such as the argument of `\text`.
    var textRanges: [Range<Int>] = []
    /// Lexeme indices of command names inside `\begin{…}` and `\end{…}`.
    var environmentNameLexemes: Set<Int> = []
}

struct StructureParser {
    let lexer: Lexer
    let table: CommandTable
    private(set) var tree = SyntaxTree()
    private var position = 0
    /// Open `\begin` spans waiting for their `\end`.
    private var openEnvironments: [(name: String, begin: Range<Int>, nameRange: Range<Int>)] = []
    /// Open `\left` delimiters waiting for their `\right`.
    private var openLefts: [Range<Int>] = []

    init(_ source: String, table: CommandTable) {
        lexer = Lexer(source)
        self.table = table
        tree.lexemes = lexer.scan()
    }

    static func parse(_ source: String, table: CommandTable) -> SyntaxTree {
        var parser = StructureParser(source, table: table)
        parser.sequence(until: nil)
        for open in parser.openEnvironments {
            parser.tree.environments.append(.init(name: open.name, begin: open.begin, nameRange: open.nameRange,
                                                  end: nil, endNameRange: nil))
        }
        parser.tree.environments.sort { $0.begin.lowerBound < $1.begin.lowerBound }
        return parser.tree
    }

    private var lexemes: [Lexeme] { tree.lexemes }
    private var end: Int { lexer.units.count }

    /// Skips whitespace and comments; returns the next lexeme's index.
    private mutating func skipTrivia() -> Int? {
        while position < lexemes.count, lexemes[position].kind == .whitespace || lexemes[position].kind == .comment {
            position += 1
        }
        return position < lexemes.count ? position : nil
    }

    /// Reads items until the closing kind (or the end). Returns the closer's index.
    @discardableResult
    private mutating func sequence(until closer: Lexeme.Kind?) -> Int? {
        while position < lexemes.count {
            let lexeme = lexemes[position]
            if let closer, lexeme.kind == closer { return position }
            if lexeme.kind == .closeBrace, closer == .closeBracket { return nil }
            item()
        }
        return nil
    }

    /// One item: a group, or a command with its arguments, or a single lexeme.
    private mutating func item() {
        let index = position
        let lexeme = lexemes[index]
        switch lexeme.kind {
        case .openBrace:
            position += 1
            if let close = sequence(until: .closeBrace) {
                tree.pairs.append(.init(open: lexeme.range, close: lexemes[close].range))
                position = close + 1
            }
        case .controlWord, .controlSymbol:
            position += 1
            command(at: index)
        default:
            position += 1
        }
    }

    private mutating func command(at index: Int) {
        let name = lexer.text(lexemes[index].range)
        switch name {
        case "\\begin": environment(begin: index); return
        case "\\end": environmentEnd(at: index); return
        case "\\left": openLefts.append(lexemes[index].range); _ = delimiter(); return
        case "\\right":
            _ = delimiter()
            if let open = openLefts.popLast() { tree.pairs.append(.init(open: open, close: lexemes[index].range)) }
            return
        default: break
        }
        guard let command = table.byName[name] else { return }
        var argumentIndex = 0
        for _ in 0..<command.optionalArguments {
            let saved = position
            guard let next = skipTrivia(), lexemes[next].kind == .openBracket else { position = saved; argumentIndex += 1; continue }
            bracketArgument(owner: index, index: argumentIndex, open: next, type: command.argumentType(argumentIndex))
            argumentIndex += 1
        }
        for _ in 0..<(command.arguments ?? 0) {
            guard requiredArgument(owner: index, index: argumentIndex, type: command.argumentType(argumentIndex)) else { return }
            argumentIndex += 1
        }
    }

    /// One required argument: a braced group or a single token.
    private mutating func requiredArgument(owner: Int, index: Int, type: String?) -> Bool {
        let saved = position
        guard let next = skipTrivia() else { return false }
        let lexeme = lexemes[next]
        switch lexeme.kind {
        case .openBrace:
            position = next + 1
            let close = sequence(until: .closeBrace)
            let upper = close.map { lexemes[$0].range.upperBound } ?? end
            let innerUpper = close.map { lexemes[$0].range.lowerBound } ?? end
            let inner = lexeme.range.upperBound..<innerUpper
            tree.arguments.append(.init(owner: owner, index: index, range: lexeme.range.lowerBound..<upper,
                                        inner: inner, isOptional: false, isClosed: close != nil))
            if let close {
                tree.pairs.append(.init(open: lexeme.range, close: lexemes[close].range))
                position = close + 1
            }
            if type == "text" || type == "hbox" { tree.textRanges.append(inner) }
            return true
        case .closeBrace, .closeBracket, .alignment:
            position = saved
            return false
        default:
            position = next + 1
            tree.arguments.append(.init(owner: owner, index: index, range: lexeme.range, inner: lexeme.range,
                                        isOptional: false, isClosed: true))
            return true
        }
    }

    private mutating func bracketArgument(owner: Int, index: Int, open: Int, type: String?) {
        position = open + 1
        let close = sequence(until: .closeBracket)
        let upper = close.map { lexemes[$0].range.upperBound } ?? end
        let inner = lexemes[open].range.upperBound..<(close.map { lexemes[$0].range.lowerBound } ?? end)
        tree.arguments.append(.init(owner: owner, index: index, range: lexemes[open].range.lowerBound..<upper,
                                    inner: inner, isOptional: true, isClosed: close != nil))
        if let close {
            tree.pairs.append(.init(open: lexemes[open].range, close: lexemes[close].range))
            position = close + 1
        }
    }

    /// The delimiter after `\left`, `\middle` or `\right`.
    private mutating func delimiter() -> Range<Int>? {
        guard let next = skipTrivia() else { return nil }
        position = next + 1
        return lexemes[next].range
    }

    /// `{name}` after `\begin` or `\end`: the name and its range.
    private mutating func environmentName() -> (String, Range<Int>, Range<Int>)? {
        let saved = position
        guard let open = skipTrivia(), lexemes[open].kind == .openBrace else { position = saved; return nil }
        var i = open + 1
        while i < lexemes.count, lexemes[i].kind != .closeBrace, lexemes[i].kind != .openBrace {
            if lexemes[i].kind == .controlWord || lexemes[i].kind == .controlSymbol { tree.environmentNameLexemes.insert(i) }
            i += 1
        }
        let closed = i < lexemes.count && lexemes[i].kind == .closeBrace
        let nameRange = lexemes[open].range.upperBound..<(closed ? lexemes[i].range.lowerBound : (i < lexemes.count ? lexemes[i].range.lowerBound : end))
        let name = lexer.text(nameRange).trimmingCharacters(in: .whitespaces)
        if closed { tree.pairs.append(.init(open: lexemes[open].range, close: lexemes[i].range)) }
        position = closed ? i + 1 : i
        let whole = lexemes[open].range.lowerBound..<(closed ? lexemes[i].range.upperBound : nameRange.upperBound)
        return (name, nameRange, whole)
    }

    private mutating func environment(begin index: Int) {
        guard let (name, nameRange, whole) = environmentName() else { return }
        let begin = lexemes[index].range.lowerBound..<whole.upperBound
        openEnvironments.append((name, begin, nameRange))
        let count = table.environmentsByName[name]?.arguments ?? 0
        for argument in 0..<count {
            guard requiredArgument(owner: index, index: argument, type: nil) else { break }
        }
    }

    private mutating func environmentEnd(at index: Int) {
        guard let (name, nameRange, whole) = environmentName() else { return }
        let endRange = lexemes[index].range.lowerBound..<whole.upperBound
        // Close the innermost environment of that name, and any left open inside it.
        guard let match = openEnvironments.lastIndex(where: { $0.name == name }) else { return }
        while openEnvironments.count > match + 1 {
            let open = openEnvironments.removeLast()
            tree.environments.append(.init(name: open.name, begin: open.begin, nameRange: open.nameRange, end: nil, endNameRange: nil))
        }
        let open = openEnvironments.removeLast()
        tree.environments.append(.init(name: open.name, begin: open.begin, nameRange: open.nameRange,
                                       end: endRange, endNameRange: nameRange))
    }
}
