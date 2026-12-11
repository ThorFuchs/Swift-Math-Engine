import SwiftMathModel

/// Bounded literal-arity subset of pinned KaTeX's command declarations.
/// Every retained reference belongs to the request's real token arena.
struct TextMacroCommandScanner {
    static func scan<Input: TextMacroScanInput>(_ input: inout Input,
        work: inout TextMacroWorkBudget, arena: [UInt32: TextMacroTokenReference], allowLargeArity: Bool = false) throws -> TextMacroScannedDefinition {
        let name = try TextMacroArgumentScanner.scan(&input, delimiters: [], work: &work, validatedArena: arena)
        guard name.argumentIDs.count == 1, let nameID = name.argumentIDs.first,
              let nameToken = arena[nameID],
              allowLargeArity ? !["{", "}", "$", "&", "#", "^", "_", " "].contains(nameToken.spelling)
                : nameToken.spelling.hasPrefix("\\") && nameToken.spelling.utf8.count > 1 else {
            throw ContractError.invalid("Command declaration requires one control-sequence name")
        }
        var arityIDs: [UInt32] = [], arity = 0
        while let token = input.peek(), token.spelling == " " {
            guard arena[token.id] == token else { throw TextMacroArgumentError.mismatchedArenaToken(token.id) }
            try work.charge(.tokens, amount: 2)
            arityIDs.append(token.id)
            _ = try input.popMatching(token, work: &work, missing: TextMacroDefinitionError.missingDefinition)
        }
        if let opening = input.peek(), opening.spelling == "[" {
            guard arena[opening.id] == opening else { throw TextMacroArgumentError.mismatchedArenaToken(opening.id) }
            try work.charge(.tokens, amount: 2)
            arityIDs.append(opening.id)
            _ = try input.popMatching(opening, work: &work, missing: TextMacroDefinitionError.missingDefinition)
            var seenDigit = false, trailingSpace = false, value = 0
            while let token = input.peek(), token.spelling != "]" {
                guard arena[token.id] == token else { throw TextMacroArgumentError.mismatchedArenaToken(token.id) }
                try work.charge(.tokens, amount: 2)
                arityIDs.append(token.id)
                _ = try input.popMatching(token, work: &work, missing: TextMacroDefinitionError.missingDefinition)
                for byte in token.spelling.utf8 {
                    if byte == 32 || byte == 9 {
                        if seenDigit { trailingSpace = true }
                    } else if (48...57).contains(byte), !trailingSpace {
                        seenDigit = true
                        if !allowLargeArity && value > 9 { throw ContractError.invalid("Command arity exceeds selected limit") }
                        let (scaled, overflow1) = value.multipliedReportingOverflow(by: 10)
                        let (next, overflow2) = scaled.addingReportingOverflow(Int(byte - 48))
                        guard !overflow1, !overflow2 else { throw ContractError.limitExceeded("macro arity") }
                        value = next
                    } else { throw ContractError.invalid("Command arity must be literal digits") }
                }
            }
            guard let closing = input.peek(), arena[closing.id] == closing else {
                throw TextMacroDefinitionError.missingDefinition
            }
            try work.charge(.tokens, amount: 2)
            arityIDs.append(closing.id)
            _ = try input.popMatching(closing, work: &work, missing: TextMacroDefinitionError.missingDefinition)
            guard seenDigit, (allowLargeArity || (0...9).contains(value)) else {
                throw ContractError.invalid("Command declaration requires a literal arity from 0 through 9")
            }
            arity = value
        }
        let body = try TextMacroArgumentScanner.scan(&input, delimiters: [], work: &work, validatedArena: arena)
        guard arity <= Int.max - 2 else { throw ContractError.limitExceeded("macro arity") }
        try work.charge(.tokens, amount: arity + 2)
        return .init(nameID: nameID, parameterMarkerIDs: [], parameterNumberIDs: [],
                     delimiters: Array(repeating: [], count: arity + 1), body: body,
                     terminalHashID: nil, terminalInsertedBraceID: nil,
                     declaredArity: arity, declarationName: name, arityTokenIDs: arityIDs)
    }
}
