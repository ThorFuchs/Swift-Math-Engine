import SwiftMathModel

/// KaTeX's equation numbers and tags (src/environments/array.ts and the
/// \tag, \notag and \nonumber macros) as a stage after the builtin macros.
///
/// A row of align, gather, alignat or equation gets the next number, unless
/// it carries \notag or \nonumber. A \tag labels the row of the innermost
/// row-numbering environment it stands in (starred ones too); outside one it
/// labels the whole formula, which is then wrapped in \@tagged{…}. Each label
/// is written before its row's end as \@rowlabel followed by \text{…}; the
/// parser takes the tokens after \@rowlabel as the row's label cell.
enum EquationTagStage {
    static let rowLabel = "\\@rowlabel", tagged = "\\@tagged"
    fileprivate static let numbered: Set<String> = ["align", "gather", "alignat", "equation"]
    fileprivate static let rowNumbering: Set<String> = numbered.union(["align*", "gather*", "alignat*", "equation*"])

    static func apply(_ tape: TeXParserTokenTape, display: Bool, budgets: EngineBudgets) throws -> TeXParserTokenTape {
        typealias Item = (token: TeXToken, spelling: String)
        let items: [Item] = zip(tape.tokens, tape.spellings).map { ($0, $1) }
        if let own = items.first(where: { $0.spelling == rowLabel || $0.spelling == tagged }) {
            throw TeXFailure(code: .invalidSyntax, message: "Undefined control sequence: " + own.spelling, range: own.token.spellingRange)
        }
        let marks = ["\\tag@literal", "\\notag", "\\nonumber"]
        guard items.contains(where: { marks.contains($0.spelling) })
                || (display && environmentNames(items.map(\.spelling)).contains(where: rowNumbering.contains)) else { return tape }
        func lexed(_ source: String, at token: TeXToken) throws -> [Item] {
            let lexer = TeXLexer(bytes: Array(source.utf8), tokenBudget: budgets.tokens)
            return try lexer.scan().map {
                (TeXToken(range: token.range, spellingRange: token.spellingRange, isSpace: $0.isSpace), lexer.spelling($0))
            }
        }
        struct Frame {
            let name: String?
            let braces: Int
            var tag: [Item]? = nil, notag = false, content = false, rows = 0
            var numbers: Bool { name.map { EquationTagStage.numbered.contains($0) } ?? false }
            var labelsRows: Bool { name.map { EquationTagStage.rowNumbering.contains($0) } ?? false }
        }
        var out: [Item] = [], frames = [Frame(name: nil, braces: 0)], braces = 0, number = 0
        var i = 0
        /// The tokens of the braced (or single-token) argument after index `at`, and the index after it.
        func argument(after at: Int) throws -> ([Item], Int) {
            var j = at + 1
            while j < items.count, items[j].token.isSpace { j += 1 }
            guard j < items.count, items[j].spelling != "}" else {
                throw TeXFailure(code: .invalidSyntax, message: "Missing argument for \\tag", range: items[at].token.spellingRange)
            }
            guard items[j].spelling == "{" else { return ([items[j]], j + 1) }
            var depth = 0, k = j
            repeat {
                if items[k].spelling == "{" { depth += 1 } else if items[k].spelling == "}" { depth -= 1 }
                k += 1
            } while depth > 0 && k < items.count
            guard depth == 0 else {
                throw TeXFailure(code: .invalidSyntax, message: "Unterminated argument for \\tag", range: items[at].token.spellingRange)
            }
            return (Array(items[(j + 1)..<(k - 1)]), k)
        }
        func markContent() { if frames.count > 1 { frames[frames.count - 1].content = true } }
        /// The innermost row-numbering environment, or the formula itself.
        func owner() -> Int { frames.lastIndex(where: \.labelsRows) ?? 0 }
        func endRow(of f: Int, at token: TeXToken, closing: Bool) throws {
            var frame = frames[f]
            defer { frame.tag = nil; frame.notag = false; frame.content = false; frame.rows += 1; frames[f] = frame }
            // KaTeX drops an empty last row, and with it its number.
            if closing, !frame.content, frame.tag == nil, frame.rows > 0 { return }
            var label = frame.tag
            if label == nil, frame.numbers, !frame.notag {
                number += 1
                label = try lexed("\\text{(\(number))}", at: token)
            }
            guard let label else { return }
            out += try lexed(rowLabel, at: token) + label
        }
        while i < items.count {
            let item = items[i]
            switch item.spelling {
            case "\\tag@literal":
                guard display else {
                    throw TeXFailure(code: .invalidSyntax, message: "\\tag works only in display equations", range: item.token.spellingRange)
                }
                let (body, next) = try argument(after: i)
                let f = owner()
                guard frames[f].tag == nil else {
                    throw TeXFailure(code: .invalidSyntax, message: "Multiple \\tag", range: item.token.spellingRange)
                }
                let open = try lexed("\\text{", at: item.token), close = try lexed("}", at: item.token)
                frames[f].tag = open + body + close
                i = next; continue
            case "\\notag", "\\nonumber":
                frames[owner()].notag = true
                i += 1; continue
            case "\\begin", "\\end":
                if let (name, next) = environmentName(items.map(\.spelling), after: i) {
                    if item.spelling == "\\begin" {
                        markContent()
                        out += items[i..<next]
                        frames.append(Frame(name: name, braces: braces))
                    } else {
                        if frames.count > 1, frames.last?.name == name {
                            if frames[frames.count - 1].labelsRows { try endRow(of: frames.count - 1, at: item.token, closing: true) }
                            frames.removeLast()
                        }
                        out += items[i..<next]
                        markContent()
                    }
                    i = next; continue
                }
            case "\\\\", "\\cr":
                let f = frames.count - 1
                // KaTeX's \\ does nothing in an equation (a strict-mode warning).
                if f > 0, frames[f].braces == braces, ["equation", "equation*"].contains(frames[f].name) {
                    i += 1; continue
                }
                if f > 0, frames[f].labelsRows, frames[f].braces == braces {
                    try endRow(of: f, at: item.token, closing: false)
                    out.append(item); i += 1; continue
                }
            case "{": braces += 1
            case "}": braces -= 1
            default: break
            }
            if !item.token.isSpace { markContent() }
            out.append(item); i += 1
        }
        if let tag = frames[0].tag, let first = items.first {
            out = try lexed(tagged + "{", at: first.token) + out + lexed(rowLabel, at: first.token) + tag + lexed("}", at: first.token)
        }
        return tape.replacing(tokens: out.map(\.token), spellings: out.map(\.spelling))
    }

    /// The literal name of the environment that the \begin or \end at `index` opens or closes.
    private static func environmentName(_ spellings: [String], after index: Int) -> (String, Int)? {
        var j = index + 1
        guard j < spellings.count, spellings[j] == "{" else { return nil }
        var name = ""
        j += 1
        while j < spellings.count, spellings[j] != "}" {
            guard spellings[j].count == 1 else { return nil }
            name += spellings[j]; j += 1
        }
        return j < spellings.count ? (name, j + 1) : nil
    }

    private static func environmentNames(_ spellings: [String]) -> [String] {
        spellings.indices.compactMap { spellings[$0] == "\\begin" ? environmentName(spellings, after: $0)?.0 : nil }
    }
}
