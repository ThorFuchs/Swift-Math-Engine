// New literal-policy adapter; historical scan()/scanRawDataPilot() stay frozen.
// MIT/source derivation: TeXLexer.swift and pinned0.19.1 Parser.ts raw dispatch.
import SwiftMathModel

extension TeXLexer {
    /// E's exact schema10 policy: percent is literal only in the first raw
    /// argument; ordinary trailing EOF comments are ignored under strict=false,
    /// but an unterminated comment before a missing raw argument is unsupported.
    /// Every raw token counts despite its single flat-parser window marker.
    func scanRawDataLiteral(maximumDepth: Int) throws -> [TeXToken] {
        var result: [TeXToken] = [], cursor = 0, work = 0
        while let token = try rawToken(at: &cursor) {
            let value = spelling(token)
            if value == "%" {
                while cursor < bytes.count && bytes[cursor] != 10 { cursor += 1 }
                guard cursor < bytes.count else { break }
                cursor += 1; continue
            }
            guard work < tokenBudget else {
                throw TeXFailure(code: .resourceExhausted, message: "Token budget exhausted", range: token.range)
            }
            work += 1; result.append(token)
            if value == RawDataCommand.htmlData.spelling {
                let rawLexer = TeXLexer(bytes: bytes, tokenBudget: tokenBudget - work)
                let raw = try RawArgumentSyntax.scan(rawLexer, at: cursor, maximumDepth: maximumDepth)
                guard raw.tokenCount <= tokenBudget - work else {
                    throw TeXFailure(code: .resourceExhausted, message: "Raw lexical work budget exhausted", range: raw.range)
                }
                work += raw.tokenCount
                result.append(.init(range: raw.range, spellingRange: raw.range, isSpace: false))
                cursor = raw.next
            }
        }
        return result
    }
}
