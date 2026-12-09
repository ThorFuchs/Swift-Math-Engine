/*
 Portions of this Swift compatibility port derive from KaTeX Lexer.ts,
 Parser.ts and MacroExpander.ts at 6ea2dc97188f0cc282e05a9690418ae7fe5457ba.

 The MIT License (MIT)
 Copyright (c) 2013-2020 Khan Academy and other contributors

 Permission is hereby granted, free of charge, to any person obtaining a copy
 of this software and associated documentation files (the "Software"), to deal
 in the Software without restriction, including without limitation the rights
 to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 copies of the Software, and to permit persons to whom the Software is
 furnished to do so, subject to the following conditions:

 The above copyright notice and this permission notice shall be included in all
 copies or substantial portions of the Software.

 THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 SOFTWARE.
 */
import SwiftMathModel

// Port of the admitted subset of src/Lexer.ts at EngineContract.katexCommit.
// One immutable UTF-8 owner; tokens retain offsets, never reconstructed source.
struct TeXToken {
    let range: Range<Int>
    let spellingRange: Range<Int>
    let isSpace: Bool
}

struct TeXFailure: Error {
    let code: Diagnostic.Code
    let message: String
    let range: Range<Int>
}

struct TeXLexer {
    let bytes: [UInt8]
    let tokenBudget: Int

    func spelling(_ token: TeXToken) -> String {
        token.isSpace ? " " : String(decoding: bytes[token.spellingRange], as: UTF8.self)
    }

    func scan() throws -> [TeXToken] {
        try scan(beforeAppend: {})
    }

    /// The new text/macro path charges before the lexer retains a token.
    /// Historical callers use the same scanner with a no-op charge.
    func scan(beforeAppend: () throws -> Void) throws -> [TeXToken] {
        var result: [TeXToken] = []
        var cursor = 0
        while cursor < bytes.count {
            let start = cursor
            let byte = bytes[cursor]
            if byte == 37 && !isCombiningMark(at: cursor + 1) { // Only a bare percent token starts a comment.
                while cursor < bytes.count && bytes[cursor] != 10 { cursor += 1 }
                guard cursor < bytes.count else {
                    throw TeXFailure(code: .unsupportedFeature,
                        message: "Unterminated comment requires an unadmitted strict-warning policy", range: start..<cursor)
                }
                cursor += 1
                continue
            }
            var space = false
            var spellingEnd: Int
            if Self.isSpace(byte) {
                space = true
                repeat { cursor += 1 } while cursor < bytes.count && Self.isSpace(bytes[cursor])
                spellingEnd = cursor
            } else if byte == 92 {
                cursor += 1
                guard cursor < bytes.count else {
                    throw TeXFailure(code: .invalidSyntax, message: "Bare backslash", range: start..<cursor)
                }
                if Self.isLetter(bytes[cursor]) {
                    repeat { cursor += 1 } while cursor < bytes.count && Self.isLetter(bytes[cursor])
                    spellingEnd = cursor
                    while cursor < bytes.count && Self.isSpace(bytes[cursor]) { cursor += 1 }
                } else if Self.isSpace(bytes[cursor]) {
                    // No spacing commands are admitted yet. Preserve the entire control-space token.
                    if bytes[cursor] == 10 { cursor += 1 }
                    else {
                        while cursor < bytes.count && [UInt8(32), 13, 9].contains(bytes[cursor]) { cursor += 1 }
                        if cursor < bytes.count && bytes[cursor] == 10 { cursor += 1 }
                    }
                    while cursor < bytes.count && [UInt8(32), 13, 9].contains(bytes[cursor]) { cursor += 1 }
                    spellingEnd = cursor
                } else {
                    let length = scalarLength(at: cursor)
                    guard length < 4 else {
                        throw TeXFailure(code: .invalidSyntax, message: "Control symbols require a BMP scalar",
                                         range: start..<(cursor + length))
                    }
                    cursor += length
                    spellingEnd = cursor
                }
            } else {
                let length = scalarLength(at: cursor)
                let scalarText = String(decoding: bytes[cursor..<(cursor + length)], as: UTF8.self)
                let scalar = scalarText.unicodeScalars.first!.value
                guard scalar >= 0x21, scalar != 0x2028, scalar != 0x2029,
                      !(0xe000...0xf8ff).contains(scalar) else {
                    throw TeXFailure(code: .invalidSyntax, message: "Unexpected character", range: start..<(cursor + length))
                }
                cursor += length
                // The pinned lexer attaches U+0300...U+036F marks to the preceding scalar.
                while isCombiningMark(at: cursor) {
                    cursor += 2
                }
                spellingEnd = cursor
            }
            guard result.count < tokenBudget else {
                throw TeXFailure(code: .resourceExhausted, message: "Token budget exhausted", range: start..<cursor)
            }
            try beforeAppend()
            result.append(.init(range: start..<cursor, spellingRange: start..<spellingEnd, isSpace: space))
        }
        return result
    }

    private func scalarLength(at offset: Int) -> Int {
        let byte = bytes[offset]
        if byte < 0x80 { return 1 }
        if byte < 0xe0 { return 2 }
        if byte < 0xf0 { return 3 }
        return 4 // SourceDocument already guarantees valid UTF-8.
    }
    private func isCombiningMark(at offset: Int) -> Bool {
        offset + 1 < bytes.count && (bytes[offset] == 0xcc || (bytes[offset] == 0xcd && bytes[offset + 1] <= 0xaf))
    }
    private static func isSpace(_ byte: UInt8) -> Bool { byte == 32 || byte == 13 || byte == 10 || byte == 9 }
    private static func isLetter(_ byte: UInt8) -> Bool {
        (65...90).contains(byte) || (97...122).contains(byte) || byte == 64
    }
}

extension TeXLexer {
    /// One token with percent as an ordinary character, for the additive raw
    /// argument path only. `scan()` and its historical comment policy are
    /// unchanged. Coordinates always index the original immutable UTF-8 bytes.
    func rawToken(at cursor: inout Int) throws -> TeXToken? {
        guard cursor < bytes.count else { return nil }
        let start = cursor, byte = bytes[cursor]
        var space = false
        var spellingEnd: Int
        if Self.isSpace(byte) {
            space = true
            repeat { cursor += 1 } while cursor < bytes.count && Self.isSpace(bytes[cursor])
            spellingEnd = cursor
        } else if byte == 92 {
            cursor += 1
            guard cursor < bytes.count else { throw TeXFailure(code: .invalidSyntax, message: "Bare backslash", range: start..<cursor) }
            if Self.isLetter(bytes[cursor]) {
                repeat { cursor += 1 } while cursor < bytes.count && Self.isLetter(bytes[cursor])
                spellingEnd = cursor
                while cursor < bytes.count && Self.isSpace(bytes[cursor]) { cursor += 1 }
            } else if Self.isSpace(bytes[cursor]) {
                if bytes[cursor] == 10 { cursor += 1 }
                else {
                    while cursor < bytes.count && [UInt8(32), 13, 9].contains(bytes[cursor]) { cursor += 1 }
                    if cursor < bytes.count && bytes[cursor] == 10 { cursor += 1 }
                }
                while cursor < bytes.count && [UInt8(32), 13, 9].contains(bytes[cursor]) { cursor += 1 }
                spellingEnd = cursor
            } else {
                let length = scalarLength(at: cursor)
                guard length < 4 else { throw TeXFailure(code: .invalidSyntax, message: "Control symbols require a BMP scalar", range: start..<(cursor + length)) }
                cursor += length; spellingEnd = cursor
            }
        } else {
            let length = scalarLength(at: cursor)
            let value = String(decoding: bytes[cursor..<(cursor + length)], as: UTF8.self).unicodeScalars.first!.value
            guard value >= 0x21, value != 0x2028, value != 0x2029, !(0xE000...0xF8FF).contains(value) else {
                throw TeXFailure(code: .invalidSyntax, message: "Unexpected character", range: start..<(cursor + length))
            }
            cursor += length
            while isCombiningMark(at: cursor) { cursor += 2 }
            spellingEnd = cursor
        }
        return .init(range: start..<cursor, spellingRange: start..<spellingEnd, isSpace: space)
    }
}

extension TeXLexer {
    /// Explicit finite htmlData literal pilot. The common/default scanner is
    /// unchanged. E's separate pilot fixes strict=false, so comments at EOF are
    /// ignored only here. A raw argument occupies one source-window token for the flat
    /// parser, but every scanned raw token is charged to the lexical work cap.
    /// The new admitted parser continuation must consume that window as raw,
    /// then resume ordinary math tokens. This method does not activate a profile.
    func scanRawDataPilot(maximumDepth: Int) throws -> [TeXToken] {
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
            if value == "\\htmlData" {
                // Array value sharing is copy-on-write; no source materialization
                // or reconstructed expanded-source string is introduced.
                let rawLexer = TeXLexer(bytes: bytes, tokenBudget: tokenBudget - work)
                let raw = try RawArgumentSyntax.scan(rawLexer, at: cursor, maximumDepth: maximumDepth, ignoreCommentAtEnd: true)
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
