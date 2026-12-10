import Foundation
import SwiftMathModel

/// Macro expansion as a pre-stage of parsing. One pass runs definitions,
/// expands authored macros and the selected builtins, and yields the token
/// tape the one parser reads. A token keeps its authored range; a generated
/// token takes the range of the authored token it stands for: the argument
/// token it copies, or else the invocation that produced it.
enum TeXExpansionStage {
    /// Prototype switch: the pre-stage and the one grammar run only with SM_EXPAND set.
    static let enabled = ProcessInfo.processInfo.environment["SM_EXPAND"] != nil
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

    static func expand(_ tape: TeXParserTokenTape, source: SourceDocument, budgets: EngineBudgets) throws -> TeXParserTokenTape {
        if isIdentity(tape) { return tape }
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
            tokens.append(try state.parserToken(for: reference))
            spellings.append(spelling ?? reference.spelling)
        }
        while true {
            let inText = (groups.last ?? false) && !textMath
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
