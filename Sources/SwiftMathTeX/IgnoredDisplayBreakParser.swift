// Pinned Parser.parseSizeGroup / cr.ts / array.ts. MIT: TeXLexer.swift.
import SwiftMathModel

extension CompatibilityParser {
    /// Match the actual next lexer token, as cr.ts peeks before parseSizeGroup.
    /// Comments may separate tokens; a whitespace token prevents the option.
    /// Balanced braces hide a closing bracket just as scanArgument(true) does.
    func ignoredDisplaySize(after command: Int, depth: Int) throws
        -> (length: FeatureLength, origin: NotationOrigin, after: Int)? {
        let open = command + 1
        guard open < limit, text(at: open) == "[" else { return nil }
        var index = open + 1, braces = 0
        var literal = ""
        while index < limit {
            let token = text(at: index)
            if token == "]", braces == 0 {
                let range = tokens[open].range.lowerBound..<tokens[index].range.upperBound
                // Unlike a mandatory blank genfrac dimension, [] is invalid.
                guard !literal.isEmpty else {
                    throw TeXFailure(code: .invalidSyntax, message: "Empty optional display-break size", range: range)
                }
                let parsed = try FeatureSizeSyntax.parse(literal, range: range)
                return (parsed.value, try .init(spans: [request.sources.primary.span(range)]), index + 1)
            }
            if token == "{" { braces += 1; try checkDepth(depth + braces) }
            if token == "}" {
                guard braces > 0 else {
                    throw TeXFailure(code: .invalidSyntax, message: "Extra brace in optional display-break size", range: tokens[index].range)
                }
                braces -= 1
            }
            literal += token; index += 1
        }
        throw TeXFailure(code: .invalidSyntax, message: "Unterminated optional display-break size",
            range: tokens[open].range.lowerBound..<eofOffset)
    }

    /// Skip a semantic no-op before constructing an atom: there is no fake row,
    /// glyph, glue or warning. Original command/optional argument bytes remain
    /// on the real equation owner and in the unchanged source archive.
    func consumeIgnoredDisplayBreak(depth: Int) throws -> Bool {
        guard convergenceContext, ignoredDisplayBreakOwners.last?.environment == .equationStar,
              cursor < limit, text(at: cursor) == "\\\\" else { return false }
        let command = cursor
        let size = try ignoredDisplaySize(after: command, depth: depth)
        try featureDebit(at: tokens[command].spellingRange)
        try authoringRecord(isRule: false, at: command)
        if size != nil { try authoringRecord(isRule: false, at: command + 1) }
        let record = try IgnoredDisplayBreak(command: request.sources.primary.span(tokens[command].spellingRange),
            size: size?.length, sizeOrigin: size?.origin)
        ignoredDisplayBreakOwners[ignoredDisplayBreakOwners.count - 1].records.append(record)
        cursor = size?.after ?? (command + 1)
        return true
    }
}
