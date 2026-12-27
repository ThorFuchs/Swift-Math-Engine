import SwiftMathModel

/// Macro expansion as a pre-stage of parsing. One pass runs definitions,
/// expands authored macros and the selected builtins, and yields the token
/// tape the one parser reads. A token keeps its authored range; a generated
/// token takes the range of the authored token it stands for: the argument
/// token it copies, or else the invocation that produced it.
package enum TeXExpansionStage {
    static let definitionPrimitives: Set<String> = ["\\def", "\\gdef", "\\edef", "\\xdef",
                                                     "\\newcommand", "\\renewcommand", "\\providecommand"]
    static let expandedControls: Set<String> = ["\\TextOrMath", "\\@firstoftwo", "\\@secondoftwo", "\\expandafter", "\\cdots", "\\ce", "\\pu"]
    /// Latin-1 letters KaTeX reads as text even in math.
    static let latin1Text: Set<String> = ["Ð", "Þ", "þ"]
    /// KaTeX's text accents in math draw the same Main glyphs as these math
    /// accents (src/functions/accent.ts); \H and \c have none.
    static let mathTextAccents: [String: String] = [
        "\\'": "\\acute", "\\`": "\\grave", "\\^": "\\hat", "\\~": "\\tilde", "\\=": "\\bar",
        "\\u": "\\breve", "\\.": "\\dot", "\\\"": "\\ddot", "\\r": "\\mathring", "\\v": "\\check"]
    /// KaTeX's assignment prefixes and primitives that act on the token stream.
    static let assignmentPrimitives: Set<String> = ["\\global", "\\long", "\\let", "\\futurelet", "\\noexpand"]
    /// What KaTeX's \global and \long may prefix.
    static let prefixable: Set<String> = ["\\global", "\\long", "\\def", "\\gdef", "\\edef", "\\xdef", "\\let", "\\futurelet"]
    /// Commands whose first braced argument is raw data, never expanded.
    static let rawArgumentCommands: Set<String> = ["\\url", "\\href"]

    /// True when expansion cannot change the tape: no definition and no
    /// selected builtin. The authored tape is then the parser's input as is.
    static func isIdentity(_ tape: TeXParserTokenTape) -> Bool {
        !tape.spellings.contains {
            definitionPrimitives.contains($0) || expandedControls.contains($0) || assignmentPrimitives.contains($0)
                || mathTextAccents[$0] != nil
                || latin1Text.contains($0) || $0 == "\\begingroup" || $0 == "\\endgroup" || $0 == "\\underline"
                || KaTeXUnicodeScripts.mapped[$0] != nil || KaTeXUnicodeScripts.accented($0) != nil
                || KaTeXUnicodeScripts.textAccented($0) != nil
        }
    }

    /// The expanded tape, the global definitions KaTeX would leave in its
    /// macros object, and the number of expansions KaTeX's maxExpand counts.
    struct Expansion {
        let tape: TeXParserTokenTape
        let macros: [String: String]
        let expansions: Int
    }

    /// The spelling that carries a formula's \arraystretch to the next
    /// environment: a space token, so that every reader but the environment
    /// skips it. The lexer never yields it.
    static let arrayStretchMarker = "\\@arraystretch"

    /// KaTeX's message when maxExpand is exceeded.
    static let tooManyExpansions = "Too many expansions: infinite loop or need to increase maxExpand setting"

    /// The global definitions a formula leaves, as KaTeX's macros option
    /// spells them: with `\gdef` and its kin, and with globalGroup also the
    /// definitions outside any group. A formula that does not expand leaves
    /// none.
    package static func globalDefinitions(_ text: String, options: RenderOptions, budgets: EngineBudgets) -> [String: String] {
        let source = SourceDocument(key: .init(documentID: "definitions", revision: 0), text: text, profile: .katex0191)
        var budgets = budgets
        if let maxExpand = options.maxExpand { budgets.expansionSteps = Swift.max(budgets.expansionSteps, maxExpand) }
        let lexer = TeXLexer(bytes: Array(text.utf8), tokenBudget: budgets.tokens)
        guard let tape = try? TeXParserTokenTape.scan(source: source, lexer: lexer),
              let expanded = try? expansion(tape, source: source, budgets: budgets, maxExpand: options.maxExpand,
                                            globalGroup: options.globalGroup,
                                            optionMacros: Set(options.macros.keys)) else { return [:] }
        return expanded.macros
    }

    static func expand(_ tape: TeXParserTokenTape, source: SourceDocument, budgets: EngineBudgets) throws -> TeXParserTokenTape {
        try expansion(tape, source: source, budgets: budgets).tape
    }

    /// Expansion failures are source failures at the token being expanded.
    static func expansion(_ tape: TeXParserTokenTape, source: SourceDocument, budgets: EngineBudgets,
                          maxExpand: Int? = TextMacroWorkBudget.pinnedReferenceMaxExpand,
                          globalGroup: Bool = false, optionMacros: Set<String> = []) throws -> Expansion {
        if isIdentity(tape) { return Expansion(tape: tape, macros: [:], expansions: 0) }
        var position = 0..<0
        do {
            return try expand(tape, source: source, budgets: budgets, maxExpand: maxExpand, globalGroup: globalGroup,
                              optionMacros: optionMacros, position: &position)
        } catch let failure as TeXFailure {
            throw failure
        } catch let failure as TextMacroWorkBudget.Failure where failure.dimension == .referenceMaxExpand {
            throw TeXFailure(code: .resourceExhausted, message: tooManyExpansions, range: position)
        } catch let failure as TextMacroWorkBudget.Failure {
            throw TeXFailure(code: .resourceExhausted, message: "Macro expansion budget exhausted: \(failure.dimension)", range: position)
        } catch ContractError.limitExceeded(let budget) {
            throw TeXFailure(code: .resourceExhausted, message: "Macro expansion budget exhausted: " + budget, range: position)
        } catch {
            throw TeXFailure(code: .invalidSyntax, message: "Macro expansion failed: \(error)", range: position)
        }
    }

    private static func expand(_ tape: TeXParserTokenTape, source: SourceDocument, budgets: EngineBudgets,
                               maxExpand: Int?, globalGroup: Bool, optionMacros: Set<String>,
                               position: inout Range<Int>) throws -> Expansion {
        let state = try TextMacroFrontendState(source: source, budgets: budgets, parserTape: tape,
                                               maxExpand: maxExpand, globalGroup: globalGroup)
        state.optionMacros = optionMacros
        var stream = TextMacroTokenStream()
        try state.push(state.references, onto: &stream)
        var tokens: [TeXToken] = [], spellings: [String] = []
        // One entry per open brace group: whether it is a text group.
        var groups: [Bool] = []
        var textArgumentPending = false, rawArgumentPending = false
        var textMath = false
        // Group depths of text arguments of \underline in text, each closed
        // with one more brace (see below).
        var textUnderlines: [Int] = []
        // The brace depth at each open \begingroup.
        var semisimple: [Int] = []
        // A pending \global or \long prefix, and whether it includes \global.
        var prefixed = false, globalPrefix = false
        /// KaTeX's \def, \let and their prefixes are functions without
        /// arguments, so none of them can be a script on its own.
        func rejectAsScript(_ head: TextMacroTokenReference) throws {
            guard let script = zip(tokens, spellings).reversed().first(where: { !$0.0.isSpace })?.1,
                  script == "^" || script == "_" else { return }
            throw TeXFailure(code: .invalidSyntax,
                             message: "Got function '\(head.spelling)' with no arguments as \(script == "^" ? "superscript" : "subscript")",
                             range: try state.parserToken(for: head).spellingRange)
        }
        func emit(_ reference: TextMacroTokenReference, as spelling: String? = nil, space: Bool? = nil) throws {
            guard tokens.count < budgets.tokens else {
                throw ContractError.limitExceeded("expanded tokens")
            }
            var token = try state.parserToken(for: reference)
            if let space { token = TeXToken(range: token.range, spellingRange: token.spellingRange, isSpace: space) }
            tokens.append(monotone(token, after: tokens.last))
            spellings.append(spelling ?? reference.spelling)
        }
        while true {
            let inText = (groups.last ?? false) && !textMath
            if let next = stream.peek() { position = try state.parserToken(for: next).spellingRange }
            guard let head = try state.expandedHead(in: &stream, builtinControls: !inText, textMode: inText) else {
                if prefixed { throw ContractError.invalid("Invalid token after macro prefix") }
                break
            }
            if prefixed, !prefixable.contains(head.spelling) { throw ContractError.invalid("Invalid token after macro prefix") }
            if !prefixed, prefixable.contains(head.spelling) || ["\\global", "\\long"].contains(head.spelling) {
                try rejectAsScript(head)
            }
            if head.spelling == "\\begingroup" || head.spelling == "\\endgroup" {
                // A group for definitions only: KaTeX's semisimple group sets its
                // contents in the surrounding list, without an atom of its own.
                let token = try state.parserToken(for: head)
                _ = try state.pop(from: &stream)
                if head.spelling == "\\begingroup" {
                    semisimple.append(groups.count)
                    try state.enterScope()
                } else {
                    guard semisimple.last == groups.count else {
                        throw TeXFailure(code: .invalidSyntax, message: "Unexpected \\endgroup", range: token.spellingRange)
                    }
                    semisimple.removeLast()
                    try state.leaveScope()
                }
                continue
            }
            if head.spelling == "\\global" || head.spelling == "\\long" {
                _ = try state.pop(from: &stream)
                prefixed = true
                globalPrefix = globalPrefix || head.spelling == "\\global"
                continue
            }
            if definitionPrimitives.contains(head.spelling) {
                guard let command = try state.pop(from: &stream) else { break }
                try state.define(command: command, input: &stream, expandedControls: true, builtinControls: !inText,
                                 forceGlobal: globalPrefix)
                prefixed = false; globalPrefix = false
                continue
            }
            if head.spelling == "\\let" || head.spelling == "\\futurelet" {
                _ = try state.pop(from: &stream)
                guard let name = try state.pop(from: &stream) else { throw ContractError.invalid("Expected a control sequence") }
                if head.spelling == "\\let" {
                    // \let\name=value: spaces, then an optional = and one optional space.
                    while stream.peek()?.spelling == " " { _ = try state.pop(from: &stream) }
                    var value = try state.pop(from: &stream)
                    if value?.spelling == "=" {
                        value = try state.pop(from: &stream)
                        if value?.spelling == " " { value = try state.pop(from: &stream) }
                    }
                    try state.letAssign(name: name, value: value, global: globalPrefix)
                } else {
                    // \futurelet\name ab: the name takes b's meaning, then a b are read.
                    let middle = try state.pop(from: &stream), value = try state.pop(from: &stream)
                    try state.letAssign(name: name, value: value, global: globalPrefix)
                    try state.push([middle, value].compactMap { $0 }, onto: &stream)
                }
                prefixed = false; globalPrefix = false
                continue
            }
            if head.spelling == "\\noexpand" {
                // An expandable target stands for \relax, which draws nothing.
                _ = try state.pop(from: &stream)
                guard let target = try state.pop(from: &stream) else { continue }
                if state.hasAuthoredDefinition(target.spelling) || state.letBinding(of: target.spelling) != nil
                    || KaTeX0191BuiltinMacros.contains(target.spelling) || expandedControls.contains(target.spelling) { continue }
                try emit(target)
                continue
            }
            guard let popped = try state.pop(from: &stream) else { break }
            // A name let to a token reads as that token, at the name's place.
            let binding = state.letBinding(of: popped.spelling)
            var spelling = binding?.spelling ?? popped.spelling
            let token = popped
            if optionMacros.contains(spelling),
               mathTextAccents[spelling] != nil || spelling == "\\cdots" || spelling == "\\underline" {
                // The macros option redefines this builtin: leave the name for
                // the stage that expands those macros, as KaTeX looks them up
                // before its own.
                try emit(token, as: spelling)
                textArgumentPending = false
                continue
            }
            if !inText, let accent = mathTextAccents[spelling] { spelling = accent }
            if !inText, latin1Text.contains(spelling) {
                for piece in ["\\text", "{", spelling, "}"] { try emit(token, as: piece) }
                continue
            }
            if !inText, let script = KaTeXUnicodeScripts.mapped[spelling],
               let previous = zip(tokens, spellings).reversed().first(where: { !$0.0.isSpace })?.1,
               !KaTeXUnicodeScripts.noBase.contains(previous) {
                // KaTeX reads a run of Unicode superscripts or subscripts
                // after a base as one script (Parser.ts, handleSupSubscript).
                let isSubscript = KaTeXUnicodeScripts.subscripts.contains(spelling)
                try emit(token, as: isSubscript ? "_" : "^")
                try emit(token, as: "{")
                try emit(token, as: script)
                while let next = stream.peek(), let more = KaTeXUnicodeScripts.mapped[next.spelling],
                      KaTeXUnicodeScripts.subscripts.contains(next.spelling) == isSubscript,
                      let consumed = try state.pop(from: &stream) {
                    try emit(consumed, as: more)
                }
                try emit(token, as: "}")
                continue
            }
            if !inText, let (base, accents) = KaTeXUnicodeScripts.accented(spelling) {
                // KaTeX reads an accented letter in math as the letter under
                // its math accents (Parser.ts, parseSymbol).
                for accent in accents.reversed() { try emit(token, as: accent); try emit(token, as: "{") }
                try emit(token, as: base)
                for _ in accents { try emit(token, as: "}") }
                continue
            }
            if inText, let (base, accents) = KaTeXUnicodeScripts.textAccented(spelling) {
                // A letter with combining marks in text takes KaTeX's text
                // accents (Parser.ts, parseSymbol).
                for accent in accents.reversed() { try emit(token, as: accent); try emit(token, as: "{") }
                try emit(token, as: base)
                for _ in accents { try emit(token, as: "}") }
                continue
            }
            if spelling == "\\underline", inText, stream.peek()?.spelling == "{" {
                // KaTeX underlines text in text mode (underline.ts). Read it as
                // \underline{\text{…}}, as KaTeX's own \underbar macro does.
                try emit(token, as: "\\underline")
                try emit(token, as: "{")
                groups.append(false); try state.enterScope()
                try emit(token, as: "\\text")
                textArgumentPending = true
                textUnderlines.append(groups.count + 1)
                continue
            }
            if spelling == "\\underline", inText {
                // An unbraced argument: the next token alone.
                while let next = stream.peek(), next.spelling == " " { _ = try state.pop(from: &stream) }
                guard stream.peek().map({ $0.spelling != "}" && $0.spelling != "$" }) ?? false,
                      let argument = try state.pop(from: &stream) else {
                    throw TeXFailure(code: .invalidSyntax, message: "Expected group as argument to '\\underline'", range: position)
                }
                for piece in ["\\underline", "{", "\\text", "{"] { try emit(token, as: piece) }
                try emit(argument)
                for _ in 0..<2 { try emit(argument, as: "}") }
                continue
            }
            if spelling == "\\cdots", !inText {
                // KaTeX's \cdots is \@cdots, followed by a thin space before
                // a closing delimiter or punctuation (its spaceAfterDots).
                try emit(token, as: "\\@cdots")
                if KaTeX0191Dots.spaceFollows(stream.peek()?.spelling) { try emit(token, as: "\\,") }
                continue
            }
            if spelling == "\\begin", !inText, let stretch = state.authoredText(of: "\\arraystretch") {
                // KaTeX's parseArray reads \arraystretch when the environment
                // starts; the parser takes it from this space-like marker.
                try emit(token, as: arrayStretchMarker + "{" + stretch + "}", space: true)
            }
            try emit(token, as: spelling, space: try binding.map { try state.parserToken(for: $0).isSpace })
            if rawArgumentPending, spelling == "{" {
                // Copy the raw argument verbatim, through its closing brace.
                rawArgumentPending = false
                var depth = 1
                while depth > 0, let raw = try state.pop(from: &stream) {
                    try emit(raw)
                    if raw.spelling == "{" { depth += 1 } else if raw.spelling == "}" { depth -= 1 }
                }
                continue
            }
            switch spelling {
            case "{":
                groups.append(textArgumentPending || inText)
                textArgumentPending = false
                try state.enterScope()
            case "}":
                if let open = semisimple.last, open == groups.count {
                    throw TeXFailure(code: .invalidSyntax, message: "Expected \\endgroup before }", range: try state.parserToken(for: popped).spellingRange)
                }
                if let open = textUnderlines.last, open == groups.count {
                    textUnderlines.removeLast()
                    groups.removeLast(); try state.leaveScope()
                    try emit(popped, as: "}")
                }
                if !groups.isEmpty { groups.removeLast(); try state.leaveScope() }
            case "$" where groups.last ?? false:
                textMath.toggle()
            case let spelling where TextStyleCommand(rawValue: spelling) != nil:
                textArgumentPending = true
            case let spelling where rawArgumentCommands.contains(spelling):
                rawArgumentPending = true
            case " ":
                break
            default:
                textArgumentPending = false
            }
        }
        if !semisimple.isEmpty {
            throw TeXFailure(code: .invalidSyntax, message: "Expected \\endgroup", range: position)
        }
        return Expansion(tape: tape.replacing(tokens: tokens, spellings: spellings), macros: state.globalMacros(),
                         expansions: state.work.referenceMaxExpand)
    }

    /// Expansion can reorder tokens (swapped arguments, `\\expandafter`). The
    /// parser derives spans from the first and last token of a construct, so
    /// a token never starts before the token emitted ahead of it.
    static func monotone(_ token: TeXToken, after previous: TeXToken?) -> TeXToken {
        guard let floor = previous?.spellingRange.lowerBound, token.spellingRange.lowerBound < floor else { return token }
        func clamp(_ range: Range<Int>) -> Range<Int> {
            let lower = max(range.lowerBound, floor)
            return lower..<max(range.upperBound, lower)
        }
        return TeXToken(range: clamp(token.range), spellingRange: clamp(token.spellingRange), isSpace: token.isSpace)
    }
}

extension TextMacroFrontendState {
    /// The parser token for one expanded reference. Authored tokens keep their
    /// exact lexer ranges.
    func parserToken(for reference: TextMacroTokenReference) throws -> TeXToken {
        if Int(reference.id) < originalTokens.count { return originalTokens[Int(reference.id)] }
        let range = try authoredRange(for: reference.id)
        return TeXToken(range: range, spellingRange: range, isSpace: reference.spelling == " ")
    }

    private func authoredRange(for id: UInt32) throws -> Range<Int> {
        var current = id
        for _ in 0...expansionEvents.count {
            if Int(current) < originalTokens.count { return originalTokens[Int(current)].spellingRange }
            guard let origin = generatedOrigins[current], let event = generatedEventIndices[current],
                  expansionEvents.indices.contains(event) else {
                throw ContractError.invalid("Missing generated token origin")
            }
            switch origin {
            case .argument(let tokenID, _, _, _): current = tokenID
            case .template, .escapedHash: current = expansionEvents[event].invocationID
            }
        }
        throw ContractError.invalid("Generated token origin does not reach the source")
    }
}

extension TeXParserTokenTape {
    func replacing(tokens: [TeXToken], spellings: [String]) -> Self {
        .init(sourceKey: sourceKey, sourceProfile: sourceProfile, sourceBytes: sourceBytes, tokens: tokens, spellings: spellings)
    }
}
