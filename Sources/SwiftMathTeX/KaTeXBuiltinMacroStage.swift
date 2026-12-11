import SwiftMathModel

/// KaTeX's builtin macros (src/macros.ts) as a stage after authored
/// expansion: each invocation of a table name is replaced by its pinned
/// replacement text, its arguments substituted for #1 to #9, and the result
/// rescanned. Generated tokens take the range of their invocation; argument
/// tokens keep their own. KaTeX's \html@mathml keeps its HTML branch, the one
/// the native layouts follow; \TextOrMath keeps its math branch.
enum KaTeXBuiltinMacroStage {
    private static let choices: [String: (count: Int, keep: Int)] = [
        "\\html@mathml": (2, 0), "\\TextOrMath": (2, 1), "\\@firstoftwo": (2, 0), "\\@secondoftwo": (2, 1),
        "\\@ifstar": (2, 0)]

    /// KaTeX's macros that read the token stream itself rather than expand a
    /// fixed replacement.
    private static let primitives = Set(["\\char", "\\@char", "\\message", "\\errmessage", "\\show",
                                         "\\@ifnextchar", "\\dots", "\\dotsc", "\\dotso", "\\bra@ket", "\\bra@set"])
        .union(untrusted.keys)

    /// KaTeX's commands that need its `trust` setting, with their argument
    /// counts. Untrusted, as by default, KaTeX draws the command's name in its
    /// error colour and drops the arguments (src/Parser.ts formatUnsupportedCmd).
    private static let untrusted: [String: Int] = ["\\href": 2, "\\url": 1, "\\htmlClass": 2, "\\htmlId": 2,
                                                   "\\htmlStyle": 2, "\\htmlData": 2, "\\includegraphics": 1]

    /// Whether \\ or \newline stands outside every group, environment and fence.
    static func breaksLines(_ tape: TeXParserTokenTape) -> Bool {
        var depth = 0
        for spelling in tape.spellings {
            switch spelling {
            case "{", "\\begin", "\\left": depth += 1
            case "}", "\\end", "\\right": depth -= 1
            case "\\\\", "\\newline": if depth == 0 { return true }
            default: break
            }
        }
        return false
    }

    static func applies(to tape: TeXParserTokenTape, macros: [String: String] = [:]) -> Bool {
        tape.spellings.contains { macros[$0] != nil || KaTeXBuiltinMacroTable.definitions[$0] != nil || choices[$0] != nil || isVerbatim($0)
            || primitives.contains($0) || ["\\relax", "\\allowbreak", "\\nobreak"].contains($0) }
    }

    /// Whether a token is a whole \verb token of the lexer.
    static func isVerbatim(_ spelling: String) -> Bool {
        spelling.hasPrefix("\\verb") && spelling.count > 6
    }

    /// KaTeX's \verb (src/functions/verb.ts): its text in typewriter type,
    /// with \verb*'s spaces visible.
    private static func verbatimSource(_ spelling: String) -> String {
        let star = spelling.dropFirst(5).first == "*"
        let text = spelling.dropFirst(star ? 7 : 6).dropLast()
        let escaped: [Character: String] = ["\\": "\\textbackslash ", "{": "\\{", "}": "\\}", "$": "\\$", "&": "\\&",
            "#": "\\#", "%": "\\%", "_": "\\_", "^": "\\textasciicircum ", "~": "\\textasciitilde ",
            " ": star ? "\u{2423}" : "~"]
        return "\\text{\\texttt{" + text.map { escaped[$0] ?? String($0) }.joined() + "}}"
    }

    /// The source that draws KaTeX's \@char{code}: a textord, so a letter is upright.
    private static func characterSource(_ code: Int) -> String? {
        guard code >= 0x20, code != 0x7f, let scalar = Unicode.Scalar(code) else { return nil }
        let escaped: [Character: String] = ["{": "\\{", "}": "\\}", "\\": "\\backslash ", "#": "\\#", "$": "\\$",
            "%": "\\%", "&": "\\&", "_": "\\_", "^": "\\text{\\textasciicircum}", "~": "\\text{\\textasciitilde}",
            " ": "\\ "]
        let character = Character(scalar)
        if let source = escaped[character] { return source }
        return scalar.properties.isAlphabetic && scalar.isASCII ? "\\mathrm{\(character)}" : String(character)
    }

    /// `family` gives a symbol's atom family, which KaTeX's \dots reads.
    /// `macros` are the render options' macros; like KaTeX's, they take
    /// precedence over its builtins.
    static func expand(_ tape: TeXParserTokenTape, budgets: EngineBudgets, display: Bool = false,
                       macros: [String: String] = [:],
                       family: (String) -> KaTeX0191Dots.AtomFamily? = { _ in nil }) throws -> TeXParserTokenTape {
        guard applies(to: tape, macros: macros) || breaksLines(tape) else { return tape }
        typealias Item = (token: TeXToken, spelling: String)
        // The pending input, last element first.
        var pending: [Item] = zip(tape.tokens, tape.spellings).reversed().map { ($0, $1) }
        if breaksLines(tape), let first = tape.tokens.first, let last = tape.tokens.last {
            // KaTeX's newline (src/functions/cr.ts) outside any group breaks the
            // formula: display lines are centred, inline lines start flush left.
            func lexed(_ source: String, at token: TeXToken) throws -> [Item] {
                let lexer = TeXLexer(bytes: Array(source.utf8), tokenBudget: budgets.tokens)
                return try lexer.scan().map {
                    (TeXToken(range: token.range, spellingRange: token.spellingRange, isSpace: $0.isSpace), lexer.spelling($0))
                }
            }
            let open = try lexed(display ? "\\begin{gathered}" : "\\begin{array}{l}", at: first)
            let close = try lexed(display ? "\\end{gathered}" : "\\end{array}", at: last)
            pending = close.reversed() + pending + open.reversed()
        }
        var tokens: [TeXToken] = [], spellings: [String] = []
        var steps = 0
        func argument(for invocation: Item) throws -> [Item] {
            while let next = pending.last, next.token.isSpace { pending.removeLast() }
            guard let first = pending.popLast() else {
                throw TeXFailure(code: .invalidSyntax, message: "Missing argument for " + invocation.spelling,
                                 range: invocation.token.spellingRange)
            }
            guard first.spelling == "{" else {
                guard first.spelling != "}" else {
                    throw TeXFailure(code: .invalidSyntax, message: "Missing argument for " + invocation.spelling,
                                     range: invocation.token.spellingRange)
                }
                return [first]
            }
            var depth = 1, items: [Item] = []
            while let next = pending.popLast() {
                if next.spelling == "{" { depth += 1 } else if next.spelling == "}" { depth -= 1; if depth == 0 { return items } }
                items.append(next)
            }
            throw TeXFailure(code: .invalidSyntax, message: "Unterminated argument for " + invocation.spelling,
                             range: invocation.token.spellingRange)
        }
        while let head = pending.popLast() {
            if isVerbatim(head.spelling) {
                let lexer = TeXLexer(bytes: Array(verbatimSource(head.spelling).utf8), tokenBudget: budgets.tokens)
                let site = head.token.spellingRange
                pending += try lexer.scan().map {
                    (TeXToken(range: site, spellingRange: site, isSpace: $0.isSpace), lexer.spelling($0))
                }.reversed()
                continue
            }
            let user = macros[head.spelling]
            let choice = user == nil ? choices[head.spelling] : nil
            let body = user ?? KaTeXBuiltinMacroTable.definitions[head.spelling]
            // \relax is a no-op; \allowbreak and \nobreak are glyphless spacing
            // symbols whose only effect, a line-break hint, has no meaning here.
            if user == nil, ["\\relax", "\\allowbreak", "\\nobreak"].contains(head.spelling) { continue }
            if user == nil, primitives.contains(head.spelling) {
                steps += 1
                guard steps <= budgets.expansionSteps else {
                    throw TeXFailure(code: .resourceExhausted, message: "Macro expansion budget exhausted: expansion steps",
                                     range: head.token.spellingRange)
                }
                let site = head.token.spellingRange
                func failure(_ message: String) -> TeXFailure { TeXFailure(code: .invalidSyntax, message: message, range: site) }
                var source = ""
                switch head.spelling {
                case let name where untrusted[name] != nil:
                    if name == "\\includegraphics" {
                        while let next = pending.last, next.token.isSpace { pending.removeLast() }
                        if pending.last?.spelling == "[" {
                            while let next = pending.popLast(), next.spelling != "]" {}
                        }
                    }
                    for _ in 0..<untrusted[name]! { _ = try argument(for: head) }
                    source = "\\textcolor{#cc0000}{\\text{\\textbackslash " + name.dropFirst() + "}}"
                case "\\message", "\\errmessage":
                    _ = try argument(for: head) // KaTeX logs the argument and draws nothing
                case "\\show":
                    _ = pending.popLast()
                case "\\@ifnextchar":
                    // The second argument if the next token is the first, else the third.
                    let test = try argument(for: head), yes = try argument(for: head), no = try argument(for: head)
                    while let next = pending.last, next.token.isSpace { pending.removeLast() }
                    let matches = test.count == 1 && test[0].spelling == pending.last?.spelling
                    pending += (matches ? yes : no).reversed()
                    continue
                case "\\dots":
                    // KaTeX chooses the dots by the token that follows.
                    let next = pending.last?.spelling
                    source = KaTeX0191Dots.automatic(next: next, family: next.flatMap(family)).rawValue
                case "\\dotsc", "\\dotso":
                    let next = pending.last?.spelling
                    let thin = KaTeX0191Dots.spaceFollows(next) && (head.spelling == "\\dotso" || next != ",")
                    source = thin ? "\\ldots\\," : "\\ldots"
                case "\\bra@ket", "\\bra@set":
                    // braket.sty: | (or ||, or \| when a double middle is given)
                    // becomes the middle; \bra@set replaces only the first one.
                    let left = try argument(for: head), middle = try argument(for: head)
                    let double = try argument(for: head), right = try argument(for: head)
                    let body = try argument(for: head)
                    let once = head.spelling == "\\bra@set"
                    // Generated pieces take the span of what they stand for: a
                    // middle the bar it replaces, the right side the body's end.
                    func placed(_ items: [Item], at token: TeXToken) -> [Item] {
                        items.map { (TeXToken(range: token.range, spellingRange: token.spellingRange, isSpace: $0.token.isSpace), $0.spelling) }
                    }
                    var out: [Item] = [], used = false, index = 0
                    while index < body.count {
                        let spelling = body[index].spelling
                        if !(once && used), spelling == "|" {
                            if !double.isEmpty, index + 1 < body.count, body[index + 1].spelling == "|" {
                                out += placed(double, at: body[index].token); index += 2
                            } else { out += placed(middle, at: body[index].token); index += 1 }
                            used = true; continue
                        }
                        if !(once && used), spelling == "\\|", !double.isEmpty {
                            out += placed(double, at: body[index].token); index += 1; used = true; continue
                        }
                        out.append(body[index]); index += 1
                    }
                    pending += (left + out + placed(right, at: body.last?.token ?? head.token)).reversed()
                    continue
                case "\\@char":
                    let digits = try argument(for: head).map(\.spelling).joined()
                    guard let code = Int(digits) else { throw failure("\\@char has non-numeric argument") }
                    guard let text = characterSource(code) else { throw failure("\\@char with invalid code point " + digits) }
                    source = text
                default: // \char: a decimal, 'octal, "hex or `character code
                    guard var token = pending.popLast() else { throw failure("Missing character code for \\char") }
                    var code: Int
                    let base: Int?
                    switch token.spelling {
                    case "'": base = 8
                    case "\"": base = 16
                    case "`": base = nil
                    default: base = 10
                    }
                    if let base {
                        if base != 10 {
                            guard let next = pending.popLast() else { throw failure("Missing character code for \\char") }
                            token = next
                        }
                        guard let digit = token.spelling.count == 1 ? token.spelling.first?.hexDigitValue : nil, digit < base else {
                            throw failure("Invalid base-\(base) digit " + token.spelling)
                        }
                        code = digit
                        while let next = pending.last, next.spelling.count == 1, let digit = next.spelling.first?.hexDigitValue,
                              digit < base {
                            code = code * base + digit
                            guard code <= 0x10ffff else { throw failure("\\char code out of range") }
                            pending.removeLast()
                        }
                    } else {
                        guard let next = pending.popLast() else { throw failure("Missing character code for \\char") }
                        let spelling = next.spelling.hasPrefix("\\") ? String(next.spelling.dropFirst()) : next.spelling
                        guard let scalar = spelling.unicodeScalars.first else { throw failure("Missing character code for \\char") }
                        code = Int(scalar.value)
                    }
                    guard let text = characterSource(code) else { throw failure("\\char with invalid code point \(code)") }
                    source = text
                }
                let lexer = TeXLexer(bytes: Array(source.utf8), tokenBudget: budgets.tokens)
                let generated = try lexer.scan()
                pending += generated.map {
                    (TeXToken(range: site, spellingRange: site, isSpace: $0.isSpace), lexer.spelling($0))
                }.reversed()
                continue
            }
            guard choice != nil || body != nil else {
                var spelling = head.spelling
                if spelling == "\\cdots", KaTeX0191Dots.resolve(.centered, expandedNext: nil, expandedNextFamily: nil,
                        future: pending.last?.spelling) == [.centered] {
                    spelling = "\\@cdots" // as in the authored stage: \@cdots unless a closing token follows
                }
                guard tokens.count < budgets.tokens else {
                    throw TeXFailure(code: .resourceExhausted, message: "Macro expansion budget exhausted: expanded tokens",
                                     range: head.token.spellingRange)
                }
                tokens.append(TeXExpansionStage.monotone(head.token, after: tokens.last)); spellings.append(spelling)
                continue
            }
            steps += 1
            guard steps <= budgets.expansionSteps else {
                throw TeXFailure(code: .resourceExhausted, message: "Macro expansion budget exhausted: expansion steps",
                                 range: head.token.spellingRange)
            }
            var replacement: [Item]
            if let choice {
                var arguments: [[Item]] = []
                for _ in 0..<choice.count { arguments.append(try argument(for: head)) }
                if head.spelling == "\\@ifstar" {
                    // The first branch if a star follows, which it consumes.
                    while let next = pending.last, next.token.isSpace { pending.removeLast() }
                    if pending.last?.spelling == "*" { pending.removeLast(); replacement = arguments[0] } else { replacement = arguments[1] }
                } else { replacement = arguments[choice.keep] }
            } else {
                let lexer = TeXLexer(bytes: Array(body!.utf8), tokenBudget: budgets.tokens)
                let generated = try lexer.scan()
                let site = head.token.spellingRange
                let template: [Item] = generated.map {
                    (TeXToken(range: site, spellingRange: site, isSpace: $0.isSpace), lexer.spelling($0))
                }
                var count = 0, scan = 0
                while scan + 1 < template.count {
                    guard template[scan].spelling == "#" else { scan += 1; continue }
                    if let digit = Int(template[scan + 1].spelling), (1...9).contains(digit) { count = max(count, digit) }
                    scan += 2 // ## is a literal #, never a parameter
                }
                var arguments: [[Item]] = []
                for _ in 0..<count { arguments.append(try argument(for: head)) }
                replacement = []
                var index = 0
                while index < template.count {
                    if template[index].spelling == "#", index + 1 < template.count,
                       let digit = Int(template[index + 1].spelling), (1...count).contains(digit) {
                        replacement += arguments[digit - 1]; index += 2
                    } else if template[index].spelling == "#", index + 1 < template.count, template[index + 1].spelling == "#" {
                        replacement.append(template[index]); index += 2 // ## is a literal #
                    } else {
                        replacement.append(template[index]); index += 1
                    }
                }
            }
            guard pending.count + replacement.count + tokens.count <= budgets.tokens else {
                throw TeXFailure(code: .resourceExhausted, message: "Macro expansion budget exhausted: expanded tokens",
                                 range: head.token.spellingRange)
            }
            pending += replacement.reversed()
        }
        return tape.replacing(tokens: tokens, spellings: spellings)
    }
}
