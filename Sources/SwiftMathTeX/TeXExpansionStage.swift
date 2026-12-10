import SwiftMathModel

/// Macro expansion as a pre-stage of parsing. One pass runs definitions,
/// expands authored macros and the selected builtins, and yields the token
/// tape the one parser reads. A token keeps its authored range; a generated
/// token takes the range of the authored token it stands for: the argument
/// token it copies, or else the invocation that produced it.
enum TeXExpansionStage {
    static let definitionPrimitives: Set<String> = ["\\def", "\\gdef", "\\edef", "\\xdef",
                                                     "\\newcommand", "\\renewcommand", "\\providecommand"]
    static let expandedControls: Set<String> = ["\\TextOrMath", "\\@firstoftwo", "\\@secondoftwo", "\\expandafter", "\\cdots"]
    /// Commands whose first braced argument is raw data, never expanded.
    static let rawArgumentCommands: Set<String> = ["\\url", "\\href"]

    /// True when expansion cannot change the tape: no definition and no
    /// selected builtin. The authored tape is then the parser's input as is.
    static func isIdentity(_ tape: TeXParserTokenTape) -> Bool {
        !tape.spellings.contains { definitionPrimitives.contains($0) || expandedControls.contains($0) }
    }

    /// Expansion failures are source failures at the token being expanded.
    static func expand(_ tape: TeXParserTokenTape, source: SourceDocument, budgets: EngineBudgets) throws -> TeXParserTokenTape {
        if isIdentity(tape) { return tape }
        var position = 0..<0
        do {
            return try expand(tape, source: source, budgets: budgets, position: &position)
        } catch let failure as TeXFailure {
            throw failure
        } catch let failure as TextMacroWorkBudget.Failure {
            throw TeXFailure(code: .resourceExhausted, message: "Macro expansion budget exhausted: \(failure.dimension)", range: position)
        } catch ContractError.limitExceeded(let budget) {
            throw TeXFailure(code: .resourceExhausted, message: "Macro expansion budget exhausted: " + budget, range: position)
        } catch {
            throw TeXFailure(code: .invalidSyntax, message: "Macro expansion failed: \(error)", range: position)
        }
    }

    private static func expand(_ tape: TeXParserTokenTape, source: SourceDocument, budgets: EngineBudgets,
                               position: inout Range<Int>) throws -> TeXParserTokenTape {
        let state = try TextMacroFrontendState(source: source, budgets: budgets, parserTape: tape)
        var stream = TextMacroTokenStream()
        try state.push(state.references, onto: &stream)
        var tokens: [TeXToken] = [], spellings: [String] = []
        // One entry per open brace group: whether it is a text group.
        var groups: [Bool] = []
        var textArgumentPending = false, rawArgumentPending = false
        var textMath = false
        func emit(_ reference: TextMacroTokenReference, as spelling: String? = nil) throws {
            guard tokens.count < budgets.tokens else {
                throw ContractError.limitExceeded("expanded tokens")
            }
            tokens.append(monotone(try state.parserToken(for: reference), after: tokens.last))
            spellings.append(spelling ?? reference.spelling)
        }
        while true {
            let inText = (groups.last ?? false) && !textMath
            if let next = stream.peek() { position = try state.parserToken(for: next).spellingRange }
            guard let head = try state.expandedHead(in: &stream, builtinControls: !inText) else { break }
            if definitionPrimitives.contains(head.spelling) {
                guard let command = try state.pop(from: &stream) else { break }
                try state.define(command: command, input: &stream, expandedControls: true, builtinControls: !inText)
                continue
            }
            guard let token = try state.pop(from: &stream) else { break }
            if token.spelling == "\\cdots", !inText,
               KaTeX0191Dots.resolve(.centered, expandedNext: nil, expandedNextFamily: nil, future: stream.peek()?.spelling) == [.centered] {
                // KaTeX's \cdots is \@cdots unless a closing token follows.
                try emit(token, as: "\\@cdots")
                continue
            }
            try emit(token)
            if rawArgumentPending, token.spelling == "{" {
                // Copy the raw argument verbatim, through its closing brace.
                rawArgumentPending = false
                var depth = 1
                while depth > 0, let raw = try state.pop(from: &stream) {
                    try emit(raw)
                    if raw.spelling == "{" { depth += 1 } else if raw.spelling == "}" { depth -= 1 }
                }
                continue
            }
            switch token.spelling {
            case "{":
                groups.append(textArgumentPending || inText)
                textArgumentPending = false
                try state.enterScope()
            case "}":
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
        return tape.replacing(tokens: tokens, spellings: spellings)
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
