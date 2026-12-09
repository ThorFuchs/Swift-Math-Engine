// Additive literal raw argument scanner derived from KaTeX0.19.1 Parser.ts
// raw dispatch (lines591–602), parseStringGroup and MacroExpander.consumeArg.
// Observed source:8000fbd4e29cca2c0cb1e88b745af3ed2f436b66. MIT: TeXLexer.swift.
import SwiftMathModel

/// Internal syntax helper, not a second source model or a released selector.
/// Caller handles admission, the actual consumer and any trust/placeholder policy.
/// Expansion-bearing tokens are refused until the bounded expansion seam exists.
enum RawArgumentSyntax {
    static func scan(_ lexer: TeXLexer, at start: Int, maximumDepth: Int, ignoreCommentAtEnd: Bool = false) throws
        -> (text: String, range: Range<Int>, contents: Range<Int>, next: Int, tokenCount: Int) {
        guard start >= 0, start <= lexer.bytes.count,
              start == lexer.bytes.count || (lexer.bytes[start] & 0xC0) != 0x80 else {
            throw TeXFailure(code: .invalidSyntax, message: "Raw argument does not start at a source scalar boundary", range: 0..<0)
        }
        var cursor = start, count = 0
        func fail(_ code: Diagnostic.Code, _ message: String, _ range: Range<Int>) -> TeXFailure {
            .init(code: code, message: message, range: range)
        }
        //0.19.1 consumes spaces/comments BEFORE changing percent category.
        var first: TeXToken?
        while let token = try lexer.rawToken(at: &cursor) {
            let spelling = lexer.spelling(token)
            if spelling == "%" {
                while cursor < lexer.bytes.count && lexer.bytes[cursor] != 10 { cursor += 1 }
                guard cursor < lexer.bytes.count else {
                    if ignoreCommentAtEnd { break }
                    throw fail(.unsupportedFeature, "Unterminated leading comment requires the selected strict-warning policy", token.range.lowerBound..<cursor)
                }
                cursor += 1; continue
            }
            guard count < lexer.tokenBudget else { throw fail(.resourceExhausted, "Raw argument token budget exhausted", token.range) }
            count += 1
            if token.isSpace { continue }
            first = token; break
        }
        guard let first else { throw fail(.invalidSyntax, "Expected raw argument", cursor..<cursor) }
        let grouped = lexer.spelling(first) == "{"
        if lexer.spelling(first) == "}" { throw fail(.invalidSyntax, "Extra closing brace in raw argument", first.range) }
        var depth = grouped ? 1 : 0
        guard depth <= maximumDepth else { throw fail(.resourceExhausted, "Raw argument nesting budget exhausted", first.range) }
        var pieces: [String] = [], payloadBytes = 0
        func append(_ token: TeXToken) throws {
            let value = lexer.spelling(token)
            // These are unexpandable registered control symbols in the literal
            // pilot. Other control tokens/~ can expand in the real gullet; never
            // silently return their authored spelling as an expanded result.
            if value == "~" || (value.hasPrefix("\\") && !["\\{", "\\}", "\\%", "\\#", "\\$", "\\&", "\\_"].contains(value)) {
                throw fail(.unsupportedFeature, "Raw argument expansion is outside the literal pilot", token.spellingRange)
            }
            let size = value.utf8.count
            guard size <= lexer.bytes.count - payloadBytes else {
                throw fail(.resourceExhausted, "Raw argument payload budget exhausted", token.spellingRange)
            }
            payloadBytes += size; pieces.append(value)
        }
        if !grouped {
            try append(first)
            return (pieces.joined(), first.range, first.spellingRange, cursor, count)
        }
        let contentStart = first.range.upperBound
        while let token = try lexer.rawToken(at: &cursor) {
            guard count < lexer.tokenBudget else { throw fail(.resourceExhausted, "Raw argument token budget exhausted", token.range) }
            count += 1
            let value = lexer.spelling(token)
            if value == "{" {
                guard depth < maximumDepth else { throw fail(.resourceExhausted, "Raw argument nesting budget exhausted", token.range) }
                depth += 1
            } else if value == "}" {
                depth -= 1
                if depth == 0 {
                    return (pieces.joined(), first.range.lowerBound..<token.range.upperBound,
                            contentStart..<token.range.lowerBound, cursor, count)
                }
            }
            try append(token)
        }
        throw fail(.invalidSyntax, "Unterminated raw argument", first.range.lowerBound..<cursor)
    }

    /// Exact htmlData key/value grammar of the actual raw consumer. Values are
    /// inert strings here; no HTML/CSS, URL loading or trust policy is activated.
    static func htmlData(_ text: String, range: Range<Int>) throws -> [(key: String, value: String)] {
        let bytes = Array(text.utf8)
        var entries: [[UInt8]] = [], current: [UInt8] = [], cursor = 0
        while cursor < bytes.count {
            if cursor + 2 < bytes.count, bytes[cursor] == 123, bytes[cursor + 1] == 44, bytes[cursor + 2] == 125 {
                current.append(44); cursor += 3
            } else if bytes[cursor] == 44 {
                entries.append(current); current = []; cursor += 1
            } else { current.append(bytes[cursor]); cursor += 1 }
        }
        entries.append(current)
        var result: [(key: String, value: String)] = [], indices: [[UInt8]: Int] = [:]
        for entry in entries {
            guard let equals = entry.firstIndex(of: 61) else {
                throw TeXFailure(code: .invalidSyntax, message: "htmlData key/value is missing equals sign", range: range)
            }
            let key = trimJavaScriptWhitespace(String(decoding: entry[..<equals], as: UTF8.self))
            let name = "data-" + key, value = String(decoding: entry[(equals + 1)...], as: UTF8.self)
            // JavaScript object keys compare exact UTF-16/code-point sequences;
            // Swift String dictionary equality folds canonical equivalents.
            // Index UTF-8 bytes to preserve distinct authored attribute names.
            let bytes = Array(name.utf8)
            if let index = indices[bytes] { result[index] = (name, value) }
            else { indices[bytes] = result.count; result.append((name, value)) }
        }
        return result
    }

    private static func trimJavaScriptWhitespace(_ text: String) -> String {
        // String.trim's exact ECMAScript set; Foundation's whitespace set also
        // contains characters (for example U+0085) that the upstream does not trim.
        func space(_ scalar: UnicodeScalar) -> Bool {
            switch scalar.value {
            case 0x9...0xD, 0x20, 0xA0, 0x1680, 0x2000...0x200A,
                 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF: true
            default: false
            }
        }
        let scalars = text.unicodeScalars
        var lower = scalars.startIndex, upper = scalars.endIndex
        while lower < upper, space(scalars[lower]) { lower = scalars.index(after: lower) }
        while lower < upper {
            let last = scalars.index(before: upper)
            guard space(scalars[last]) else { break }
            upper = last
        }
        return String(scalars[lower..<upper])
    }
}
