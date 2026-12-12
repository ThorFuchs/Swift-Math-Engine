import SwiftMathModel

/// A scanned, unexpanded definition; token IDs refer to the shared frontend
/// arena. It is not a binding, an authenticated document or a parser result.
struct TextMacroScannedDefinition: Equatable {
    let nameID: UInt32
    let parameterMarkerIDs: [UInt32]
    let parameterNumberIDs: [UInt32]
    let delimiters: [[UInt32]]
    let body: TextMacroScannedArgument
    let terminalHashID: UInt32?
    let terminalInsertedBraceID: UInt32?
    /// Explicit arity is used only for LaTeX command declarations. Its token
    /// references are actual input, never synthesized `#1` signatures.
    var declaredArity: Int? = nil
    var declarationName: TextMacroScannedArgument? = nil
    var arityTokenIDs: [UInt32] = []
    /// For an expanded definition, retain the actual pre-expansion argument.
    var unexpandedBody: TextMacroScannedArgument? = nil
    var parameterCount: Int { declaredArity ?? parameterNumberIDs.count }
}

enum TextMacroDefinitionError: Error, Equatable {
    case invalidName(tokenID: UInt32)
    case missingDefinition
    case invalidParameter(tokenID: UInt32)
    case outOfOrderParameter(tokenID: UInt32)
}

/// Pinned KaTeX 0.19.1 `def.ts` parameter/replacement scan. Scanning is
/// iterative, does not execute `edef`, and is not yet in an admitted profile.
struct TextMacroDefinitionScanner {
    static func scan(_ input: [TextMacroTokenReference], cursor: inout Int,
                     work: inout TextMacroWorkBudget) throws -> TextMacroScannedDefinition {
        guard cursor >= 0, cursor <= input.count else { throw TextMacroDefinitionError.missingDefinition }
        var reader = TextMacroArrayInput(tokens: input, cursor: cursor)
        defer { cursor = reader.cursor }
        return try scan(&reader, work: &work)
    }

    static func scan<Input: TextMacroScanInput>(_ input: inout Input,
                     work: inout TextMacroWorkBudget,
                     validatedArena: [UInt32: TextMacroTokenReference]? = nil) throws -> TextMacroScannedDefinition {
        func validate(_ token: TextMacroTokenReference) throws {
            guard let validatedArena else { return }
            guard let known = validatedArena[token.id], known == token else {
                throw TextMacroArgumentError.mismatchedArenaToken(token.id)
            }
        }
        guard let name = input.peek() else { throw TextMacroDefinitionError.missingDefinition }
        try validate(name)
        try work.charge(.tokens, amount: 2)
        _ = try input.popMatching(name, work: &work, missing: TextMacroDefinitionError.missingDefinition)
        let forbidden = ["\\", "{", "}", "$", "&", "#", "^", "_", "EOF"]
        guard !forbidden.contains(where: { equal(name.spelling, $0) }) else {
            throw TextMacroDefinitionError.invalidName(tokenID: name.id)
        }
        var markers: [UInt32] = [], numbers: [UInt32] = []
        var delimiters: [[UInt32]] = [[]]
        var terminalHash: UInt32?, insertedBrace: UInt32?
        while true {
            guard let token = input.peek() else { throw TextMacroDefinitionError.missingDefinition }
            try validate(token)
            if equal(token.spelling, "{") { break }
            try work.charge(.tokens, amount: 2)
            _ = try input.popMatching(token, work: &work, missing: TextMacroDefinitionError.missingDefinition)
            if equal(token.spelling, "#") {
                guard let following = input.peek() else { throw TextMacroDefinitionError.missingDefinition }
                try validate(following)
                if equal(following.spelling, "{") {
                    try work.charge(.tokens, amount: 2)
                    terminalHash = token.id; insertedBrace = following.id
                    delimiters[delimiters.count - 1].append(following.id)
                    break
                }
                try work.charge(.tokens, amount: 2)
                _ = try input.popMatching(following, work: &work, missing: TextMacroDefinitionError.missingDefinition)
                let bytes = following.spelling.utf8
                guard bytes.count == 1, let digit = bytes.first, (49...57).contains(digit) else {
                    throw TextMacroDefinitionError.invalidParameter(tokenID: following.id)
                }
                guard Int(digit - 48) == markers.count + 1 else {
                    throw TextMacroDefinitionError.outOfOrderParameter(tokenID: following.id)
                }
                markers.append(token.id); numbers.append(following.id); delimiters.append([])
            } else { delimiters[delimiters.count - 1].append(token.id) }
        }
        let body = try TextMacroArgumentScanner.scan(&input, delimiters: [], work: &work, validatedArena: validatedArena)
        try work.charge(.tokens) // retained definition record
        return .init(nameID: name.id, parameterMarkerIDs: markers, parameterNumberIDs: numbers,
                     delimiters: delimiters, body: body, terminalHashID: terminalHash, terminalInsertedBraceID: insertedBrace)
    }

    private static func equal(_ a: String, _ b: String) -> Bool { a.utf8.elementsEqual(b.utf8) }
}
