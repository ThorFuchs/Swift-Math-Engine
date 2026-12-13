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
        // KaTeX reads the URL and HTML arguments raw: % is no comment there.
        var rawDepth = 0, rawPending = false
        while cursor < bytes.count {
            let start = cursor
            let byte = bytes[cursor]
            if rawDepth > 0 {
                if byte == 123 { rawDepth += 1 } else if byte == 125 { rawDepth -= 1 }
            } else if rawPending, byte == 123 {
                rawDepth = 1; rawPending = false
            } else if rawPending, !Self.isSpace(byte) { rawPending = false }
            if byte == 37 && rawDepth == 0 && !isCombiningMark(at: cursor + 1) { // Only a bare percent token starts a comment.
                // KaTeX warns, and reads nothing more, when no newline ends a comment.
                while cursor < bytes.count && bytes[cursor] != 10 { cursor += 1 }
                if cursor < bytes.count { cursor += 1 }
                continue
            }
            var space = false
            var spellingEnd: Int
            if Self.isSpace(byte) {
                space = true
                repeat { cursor += 1 } while cursor < bytes.count && Self.isSpace(bytes[cursor])
                spellingEnd = cursor
            } else if byte == 92, let end = try verbatimEnd(at: cursor) {
                // KaTeX's \verb (or \verb*) and its text up to the same delimiter are one token.
                cursor = end
                spellingEnd = cursor
            } else if byte == 92 {
                cursor += 1
                guard cursor < bytes.count else {
                    throw TeXFailure(code: .invalidSyntax, message: "Bare backslash", range: start..<cursor)
                }
                if Self.isLetter(bytes[cursor]) {
                    repeat { cursor += 1 } while cursor < bytes.count && Self.isLetter(bytes[cursor])
                    spellingEnd = cursor
                    if Self.rawArgumentCommands.contains(String(decoding: bytes[start..<spellingEnd], as: UTF8.self)) { rawPending = true }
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
                let scalar = scalarText.unicodeScalars.first?.value ?? 0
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

    /// Commands whose first argument KaTeX reads raw.
    static let rawArgumentCommands: Set<String> = ["\\url", "\\href", "\\htmlClass", "\\htmlId", "\\htmlStyle", "\\htmlData"]

    /// The end of a \verb token at `offset`: \verb, an optional *, a delimiter
    /// (not a letter, nor * without the star), the text and the same delimiter
    /// again on the same line. Nil when no \verb starts here.
    private func verbatimEnd(at offset: Int) throws -> Int? {
        let name = Array("\\verb".utf8)
        guard offset + name.count < bytes.count, Array(bytes[offset..<(offset + name.count)]) == name else { return nil }
        var cursor = offset + name.count
        if bytes[cursor] == 42 { cursor += 1 } else if Self.isLetter(bytes[cursor]) { return nil }
        guard cursor < bytes.count else {
            throw TeXFailure(code: .invalidSyntax, message: "\\verb ended by end of line instead of matching delimiter", range: offset..<cursor)
        }
        let length = scalarLength(at: cursor)
        let delimiter = bytes[cursor..<(cursor + length)]
        cursor += length
        while cursor + length <= bytes.count, bytes[cursor] != 10 {
            if bytes[cursor..<(cursor + length)] == delimiter { return cursor + length }
            cursor += scalarLength(at: cursor)
        }
        throw TeXFailure(code: .invalidSyntax, message: "\\verb ended by end of line instead of matching delimiter", range: offset..<cursor)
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
