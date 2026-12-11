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

    static func applies(to tape: TeXParserTokenTape) -> Bool {
        tape.spellings.contains { KaTeXBuiltinMacroTable.definitions[$0] != nil || choices[$0] != nil
            || ["\\relax", "\\allowbreak", "\\nobreak"].contains($0) }
    }

    static func expand(_ tape: TeXParserTokenTape, budgets: EngineBudgets) throws -> TeXParserTokenTape {
        guard applies(to: tape) else { return tape }
        typealias Item = (token: TeXToken, spelling: String)
        // The pending input, last element first.
        var pending: [Item] = zip(tape.tokens, tape.spellings).reversed().map { ($0, $1) }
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
            let choice = choices[head.spelling]
            let body = KaTeXBuiltinMacroTable.definitions[head.spelling]
            // \relax is a no-op; \allowbreak and \nobreak are glyphless spacing
            // symbols whose only effect, a line-break hint, has no meaning here.
            if ["\\relax", "\\allowbreak", "\\nobreak"].contains(head.spelling) { continue }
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
