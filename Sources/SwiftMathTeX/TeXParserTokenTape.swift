import SwiftMathModel

/// The original lexer result and its byte-exact spellings, shared by the
/// production parser and a future request-local macro cursor. This contains
/// authored tokens only: generated tokens must never be represented by made-up
/// TeXToken byte ranges.
struct TeXParserTokenTape {
    enum LexingMode: Equatable { case ordinary, rawDataLiteral }
    let sourceKey: SourceKey
    let sourceProfile: SourceProfile
    let sourceBytes: [UInt8]
    let tokens: [TeXToken]
    let spellings: [String]
    let mode: LexingMode

    private init(source: SourceDocument, lexer: TeXLexer, tokens: [TeXToken], mode: LexingMode) {
        self.sourceKey = source.key
        self.sourceProfile = source.profile
        self.sourceBytes = lexer.bytes
        self.tokens = tokens
        self.spellings = tokens.map { lexer.spelling($0) }
        self.mode = mode
    }

    static func scan(source: SourceDocument, lexer: TeXLexer, mode: LexingMode, maximumDepth: Int,
                     beforeAppend: () throws -> Void = {}) throws -> Self {
        guard lexer.bytes.elementsEqual(source.text.utf8) else {
            throw ContractError.invalid("Parser lexer does not match its authored source")
        }
        let tokens: [TeXToken]
        switch mode {
        case .ordinary: tokens = try lexer.scan(beforeAppend: beforeAppend)
        case .rawDataLiteral: tokens = try lexer.scanRawDataLiteral(maximumDepth: maximumDepth)
        }
        return Self(source: source, lexer: lexer, tokens: tokens, mode: mode)
    }
}
