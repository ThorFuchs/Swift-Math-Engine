import RhoeMathModel

/// An expansion product retains references to its actual template and argument
/// tokens. Repeated substitution yields distinct output records, even where
/// they point back to the same immutable authored token.
struct TextMacroExpansionToken: Equatable {
    enum Origin: Equatable {
        case capturedToken(invocationID: UInt32, sourceID: UInt32, contributors: [UInt32])
        case template(tokenID: UInt32)
        case escapedHash(firstID: UInt32, secondID: UInt32)
        case argument(tokenID: UInt32, markerID: UInt32, numberID: UInt32, parameter: Int)
    }
    let spelling: String
    let origin: Origin
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.origin == rhs.origin && lhs.spelling.utf8.elementsEqual(rhs.spelling.utf8)
    }
}
struct TextMacroExpansionResult: Equatable {
    let invocationID: UInt32
    let definitionID: UInt32
    let prefixDelimiterIDs: [UInt32]
    let arguments: [TextMacroScannedArgument]
    let output: [TextMacroExpansionToken]
}
enum TextMacroExpansionError: Error, Equatable {
    case unknownArenaToken(UInt32)
    case missingPrefixDelimiter
    case prefixMismatch(tokenID: UInt32)
    case incompletePlaceholder(tokenID: UInt32)
    case invalidPlaceholder(tokenID: UInt32)
    case argumentNumberNotProvided(tokenID: UInt32)
    case invalidDefinition
}

/// One actual authored macro expansion. It implements the finite unexpanded
/// definition/substitution step from pinned MacroExpander.expandOnce; it does
/// not install a compiler profile, recursively expand, or issue authority.
struct TextMacroExpansion {
    static func expand(definitionID: UInt32, definition: TextMacroScannedDefinition,
                       invocationID: UInt32, arena: [UInt32: TextMacroTokenReference],
                       input: [TextMacroTokenReference], cursor: inout Int,
                       work: inout TextMacroWorkBudget) throws -> TextMacroExpansionResult {
        guard cursor >= 0, cursor <= input.count else { throw TextMacroExpansionError.invalidDefinition }
        var reader = TextMacroArrayInput(tokens: input, cursor: cursor)
        defer { cursor = reader.cursor }
        return try expand(definitionID: definitionID, definition: definition, invocationID: invocationID,
                          arena: arena, input: &reader, work: &work)
    }

    static func expand<Input: TextMacroScanInput>(definitionID: UInt32, definition: TextMacroScannedDefinition,
                       invocationID: UInt32, arena: [UInt32: TextMacroTokenReference],
                       input: inout Input, work: inout TextMacroWorkBudget) throws -> TextMacroExpansionResult {
        guard definition.delimiters.count == definition.parameterCount + 1,
              definition.parameterMarkerIDs.count == definition.parameterNumberIDs.count,
              definition.declaredArity == nil || definition.parameterMarkerIDs.isEmpty else {
            throw TextMacroExpansionError.invalidDefinition
        }
        func token(_ id: UInt32) throws -> TextMacroTokenReference {
            guard let value = arena[id], value.id == id else { throw TextMacroExpansionError.unknownArenaToken(id) }
            return value
        }
        // Upstream increments the expansion counter before consuming arguments.
        try work.charge(.expansionSteps)
        try work.charge(.referenceMaxExpand)
        var prefix: [UInt32] = []
        for id in definition.delimiters[0] {
            let expected = try token(id)
            guard let actual = input.peek() else { throw TextMacroExpansionError.missingPrefixDelimiter }
            let known = try token(actual.id)
            guard actual == known else {
                throw TextMacroArgumentError.mismatchedArenaToken(actual.id)
            }
            try work.charge(.tokens, amount: 2) // examined token and retained reference
            _ = try input.popMatching(actual, work: &work, missing: TextMacroExpansionError.missingPrefixDelimiter)
            guard equal(actual.spelling, expected.spelling) else {
                throw TextMacroExpansionError.prefixMismatch(tokenID: actual.id)
            }
            prefix.append(actual.id)
        }
        var arguments: [TextMacroScannedArgument] = []
        for ids in definition.delimiters.dropFirst() {
            // Each copied delimiter reference and retained argument record is
            // charged before allocation; lexical matching remains byte-exact.
            try work.charge(.tokens, amount: ids.count + 1)
            let delimiters = try ids.map { try token($0).spelling }
            arguments.append(try TextMacroArgumentScanner.scan(&input, delimiters: delimiters, work: &work, validatedArena: arena))
        }
        var body = definition.body.argumentIDs
        if let inserted = definition.terminalInsertedBraceID {
            try work.charge(.tokens, amount: body.count + 1)
            body.append(inserted)
        }
        var output: [TextMacroExpansionToken] = [], index = 0
        while index < body.count {
            let current = try token(body[index])
            try work.charge(.tokens) // examine actual template token
            if !arguments.isEmpty && equal(current.spelling, "#") {
                guard index + 1 < body.count else {
                    throw TextMacroExpansionError.incompletePlaceholder(tokenID: current.id)
                }
                let next = try token(body[index + 1])
                try work.charge(.tokens)
                if equal(next.spelling, "#") {
                    try work.charge(.tokens, amount: 3) // materialization plus two origin refs
                    output.append(.init(spelling: "#", origin: .escapedHash(firstID: current.id, secondID: next.id)))
                } else {
                    let bytes = next.spelling.utf8
                    guard bytes.count == 1, let digit = bytes.first, (49...57).contains(digit) else {
                        throw TextMacroExpansionError.invalidPlaceholder(tokenID: next.id)
                    }
                    let parameter = Int(digit - 48)
                    guard parameter <= arguments.count else {
                        throw TextMacroExpansionError.argumentNumberNotProvided(tokenID: next.id)
                    }
                    for id in arguments[parameter - 1].argumentIDs {
                        let argument = try token(id)
                        try work.charge(.tokens, amount: 4) // materialization plus three origin refs
                        output.append(.init(spelling: argument.spelling,
                            origin: .argument(tokenID: id, markerID: current.id, numberID: next.id, parameter: parameter)))
                    }
                }
                index += 2
            } else {
                try work.charge(.tokens, amount: 2) // materialization plus source ref
                output.append(.init(spelling: current.spelling, origin: .template(tokenID: current.id)))
                index += 1
            }
        }
        return .init(invocationID: invocationID, definitionID: definitionID,
                     prefixDelimiterIDs: prefix, arguments: arguments, output: output)
    }
    private static func equal(_ a: String, _ b: String) -> Bool { a.utf8.elementsEqual(b.utf8) }
}
