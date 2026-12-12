import SwiftMathModel

/// The original lexer result and its byte-exact spellings, shared by the
/// production parser and a future request-local macro cursor. This contains
/// authored tokens only: generated tokens must never be represented by made-up
/// TeXToken byte ranges.
struct TeXParserTokenTape {
    let sourceKey: SourceKey
    let sourceProfile: SourceProfile
    let sourceBytes: [UInt8]
    let tokens: [TeXToken]
    let spellings: [String]

    private init(source: SourceDocument, lexer: TeXLexer, tokens: [TeXToken]) {
        self.sourceKey = source.key
        self.sourceProfile = source.profile
        self.sourceBytes = lexer.bytes
        self.tokens = tokens
        self.spellings = tokens.map { lexer.spelling($0) }
    }

    init(sourceKey: SourceKey, sourceProfile: SourceProfile, sourceBytes: [UInt8], tokens: [TeXToken], spellings: [String]) {
        self.sourceKey = sourceKey; self.sourceProfile = sourceProfile
        self.sourceBytes = sourceBytes; self.tokens = tokens; self.spellings = spellings
    }

    static func scan(source: SourceDocument, lexer: TeXLexer,
                     beforeAppend: () throws -> Void = {}) throws -> Self {
        guard lexer.bytes.elementsEqual(source.text.utf8) else {
            throw ContractError.invalid("Parser lexer does not match its authored source")
        }
        return Self(source: source, lexer: lexer, tokens: try lexer.scan(beforeAppend: beforeAppend))
    }
}
