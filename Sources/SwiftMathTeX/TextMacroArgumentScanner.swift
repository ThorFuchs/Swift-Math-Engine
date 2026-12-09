import SwiftMathModel

/// References identify tokens in the shared frontend arena; spelling is not a
/// reconstructed source span.
/// Identity is unique to one request-local token arena. It is not serializable
/// or obtainable from a reference; equal numeric IDs across requests are not authority.
final class TextMacroArenaIdentity {}
struct TextMacroTokenReference: Equatable {
    let id: UInt32
    let spelling: String
    private let arenaIdentity: TextMacroArenaIdentity?
    init(id: UInt32, spelling: String, arenaIdentity: TextMacroArenaIdentity? = nil) {
        self.id = id; self.spelling = spelling; self.arenaIdentity = arenaIdentity
    }
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.spelling.utf8.elementsEqual(rhs.spelling.utf8)
            && lhs.arenaIdentity === rhs.arenaIdentity
    }
}
struct TextMacroScannedArgument: Equatable {
    let skippedSpaceIDs: [UInt32]
    let argumentIDs: [UInt32]
    let removedOuterBraceIDs: [UInt32]
    let delimiterIDs: [UInt32]
}
enum TextMacroArgumentError: Error, Equatable {
    case invalidCursor
    case mismatchedArenaToken(UInt32)
    case unexpectedEnd(expected: String)
    case extraClosingBrace(tokenID: UInt32)
}

/// The same scanner can read an original token window or the parser's flat
/// stack of original/generated chunks. No backend re-parses source text.
protocol TextMacroScanInput {
    func peek() -> TextMacroTokenReference?
    mutating func pop(work: inout TextMacroWorkBudget) throws -> TextMacroTokenReference?
}
extension TextMacroScanInput {
    /// A scanner must consume exactly the token it validated. In particular,
    /// canonical-equivalent spellings are not interchangeable source bytes.
    mutating func popMatching(_ expected: TextMacroTokenReference, work: inout TextMacroWorkBudget,
                              missing: any Error) throws -> TextMacroTokenReference {
        guard let actual = try pop(work: &work) else { throw missing }
        guard actual == expected else { throw TextMacroArgumentError.mismatchedArenaToken(actual.id) }
        return actual
    }
}
struct TextMacroArrayInput: TextMacroScanInput {
    let tokens: [TextMacroTokenReference]
    var cursor: Int
    func peek() -> TextMacroTokenReference? { cursor < tokens.count ? tokens[cursor] : nil }
    mutating func pop(work: inout TextMacroWorkBudget) throws -> TextMacroTokenReference? {
        guard let token = peek() else { return nil }
        cursor += 1
        return token
    }
}

/// Iterative port of pinned KaTeX MacroExpander.consumeArg (0.19.1).
/// Not yet installed into an admitted compiler selection.
struct TextMacroArgumentScanner {
    static func scan(_ input: [TextMacroTokenReference], cursor: inout Int,
                     delimiters: [String], work: inout TextMacroWorkBudget,
                     validatedArena: [UInt32: TextMacroTokenReference]? = nil) throws -> TextMacroScannedArgument {
        guard cursor >= 0, cursor <= input.count else { throw TextMacroArgumentError.invalidCursor }
        var reader = TextMacroArrayInput(tokens: input, cursor: cursor)
        defer { cursor = reader.cursor }
        return try scan(&reader, delimiters: delimiters, work: &work, validatedArena: validatedArena)
    }

    static func scan<Input: TextMacroScanInput>(_ input: inout Input,
                     delimiters: [String], work: inout TextMacroWorkBudget,
                     validatedArena: [UInt32: TextMacroTokenReference]? = nil) throws -> TextMacroScannedArgument {
        func validate(_ token: TextMacroTokenReference) throws {
            guard let validatedArena else { return }
            guard let original = validatedArena[token.id], original == token else {
                throw TextMacroArgumentError.mismatchedArenaToken(token.id)
            }
        }
        let delimited = !delimiters.isEmpty
        var skipped: [UInt32] = []
        if !delimited {
            while let next = input.peek(), equal(next.spelling, " ") {
                try validate(next)
                try work.charge(.tokens, amount: 2) // examined token and retained reference
                let consumed = try input.popMatching(next, work: &work, missing: TextMacroArgumentError.invalidCursor)
                skipped.append(consumed.id)
            }
        }
        guard let start = input.peek() else {
            throw TextMacroArgumentError.unexpectedEnd(expected: delimiters.first ?? "}")
        }
        var depth = 0, match = 0
        var consumed: [TextMacroTokenReference] = []
        repeat {
            guard let next = input.peek() else {
                throw TextMacroArgumentError.unexpectedEnd(expected: delimited ? delimiters[match] : "}")
            }
            try validate(next)
            try work.charge(.tokens, amount: 2)
            let token = try input.popMatching(next, work: &work, missing: TextMacroArgumentError.invalidCursor)
            consumed.append(token)
            if equal(token.spelling, "{") {
                try work.charge(.depth); depth += 1
            } else if equal(token.spelling, "}") {
                guard depth > 0 else { throw TextMacroArgumentError.extraClosingBrace(tokenID: token.id) }
                try work.leaveFrames(); depth -= 1
            }
            if delimited {
                if (depth == 0 || (depth == 1 && equal(delimiters[match], "{")))
                    && equal(token.spelling, delimiters[match]) {
                    match += 1
                    if match == delimiters.count { break }
                } else { match = 0 }
            }
        } while depth != 0 || delimited

        let delimiterCount = delimited ? delimiters.count : 0
        let bodyCount = consumed.count - delimiterCount
        var lower = 0, upper = bodyCount
        var removed: [UInt32] = []
        if upper > 0 && equal(start.spelling, "{") && equal(consumed[upper - 1].spelling, "}") {
            try work.charge(.tokens, amount: 2)
            removed = [consumed[0].id, consumed[upper - 1].id]
            lower += 1; upper -= 1
        }
        if depth > 0 { try work.leaveFrames(depth) }
        try work.charge(.tokens, amount: upper - lower + delimiterCount)
        return TextMacroScannedArgument(skippedSpaceIDs: skipped,
            argumentIDs: consumed[lower..<upper].map(\.id), removedOuterBraceIDs: removed,
            delimiterIDs: consumed[bodyCount...].map(\.id))
    }
    private static func equal(_ a: String, _ b: String) -> Bool { a.utf8.elementsEqual(b.utf8) }
}
