import SwiftMathModel

/// Flat LIFO stream of immutable token-reference chunks. Expansion inserts a
/// new chunk without copying the unconsumed tail or recursively calling the
/// parser. This component is not yet installed in an admitted compiler path.
struct TextMacroTokenStream: TextMacroScanInput {
    private struct Frame {
        /// A nil token collection is a non-consumable argument boundary.
        let tokens: [TextMacroTokenReference]?
        var cursor: Int = 0
    }
    private var frames: [Frame] = []

    var isEmpty: Bool { frames.isEmpty }
    var isAtBoundary: Bool { frames.last.map { $0.tokens == nil } ?? false }

    mutating func pushBoundary(work: inout TextMacroWorkBudget) throws {
        try work.charge(.depth)
        frames.append(Frame(tokens: nil))
    }

    mutating func closeBoundary(work: inout TextMacroWorkBudget) throws {
        guard isAtBoundary else { throw ContractError.invalid("Macro argument boundary is not exposed") }
        try work.leaveFrames()
        frames.removeLast()
    }

    mutating func push(_ tokens: [TextMacroTokenReference], work: inout TextMacroWorkBudget) throws {
        guard !tokens.isEmpty else { return }
        // Each retained token reference and the live frame are charged before
        // the stream changes; the immutable token storage is not reconstructed.
        try work.charge(.tokens, amount: tokens.count)
        try work.charge(.depth)
        frames.append(Frame(tokens: tokens))
    }

    func peek() -> TextMacroTokenReference? {
        guard let frame = frames.last, let tokens = frame.tokens else { return nil }
        return tokens[frame.cursor]
    }

    mutating func pop(work: inout TextMacroWorkBudget) throws -> TextMacroTokenReference? {
        guard let top = frames.last, let tokens = top.tokens else { return nil }
        try work.charge(.tokens) // delivered token reference
        let index = frames.count - 1
        let token = tokens[frames[index].cursor]
        frames[index].cursor += 1
        if frames[index].cursor == tokens.count {
            try work.leaveFrames()
            frames.removeLast()
        }
        return token
    }
}
