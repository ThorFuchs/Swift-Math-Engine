// Pinned Parser.parseSizeGroup grammar. MIT attribution: TeXLexer.swift.
import SwiftMathModel

/// Internal argument grammar only, not a new portable dimension/model contract.
/// The caller retains original token/source ranges and blank-vs-explicit intent.
enum FeatureSizeSyntax {
    enum PrefixState: Equatable {
        case start, sign, leadingSpace, integer, dot, fraction, numericSpace, firstUnit, unit, trailingSpace
    }

    /// Incremental form of the pin's anchored parseRegexGroup prefix grammar;
    /// callers consume a whole lexer token only when every byte is accepted.
    static func appending(_ token: String, to original: PrefixState) -> PrefixState? {
        var state = original
        for byte in token.utf8 {
            let digit = (48...57).contains(byte), letter = (97...122).contains(byte)
            switch state {
            case .start:
                if byte == 43 || byte == 45 { state = .sign }
                else if byte == 32 { state = .leadingSpace }
                else if digit { state = .integer }
                else if byte == 46 { state = .dot }
                else { return nil }
            case .sign, .leadingSpace:
                if byte == 32 { state = .leadingSpace }
                else if digit { state = .integer }
                else if byte == 46 { state = .dot }
                else { return nil }
            case .integer:
                if digit { break }
                if byte == 46 { state = .dot }
                else if byte == 32 { state = .numericSpace }
                else if letter { state = .firstUnit }
                else { return nil }
            case .dot, .fraction:
                if digit { state = .fraction }
                else if byte == 32 { state = .numericSpace }
                else if letter { state = .firstUnit }
                else { return nil }
            case .numericSpace:
                if byte == 32 { break }
                if letter { state = .firstUnit } else { return nil }
            case .firstUnit:
                if letter { state = .unit }
                else if byte == 32 { state = .trailingSpace }
                else { return nil }
            case .unit, .trailingSpace:
                guard byte == 32 else { return nil }
                state = .trailingSpace
            }
        }
        return state
    }

    /// The pin deliberately uses an UNANCHORED final numeric/two-letter-unit
    /// match, including for braced strings. Do not replace it with a stricter
    /// whole-string decimal parser. Bounds are explicit source resource limits.
    static func parse(_ text: String, range: Range<Int>) throws -> (value: FeatureLength, isBlank: Bool) {
        if text.isEmpty { return (.init(value: 0, unit: .pt), true) }
        let bytes = Array(text.utf8)
        func invalid(_ message: String) -> TeXFailure { .init(code: .invalidSyntax, message: message, range: range) }
        func exhausted(_ message: String) -> TeXFailure { .init(code: .resourceExhausted, message: message, range: range) }
        func digit(_ byte: UInt8) -> Bool { (48...57).contains(byte) }
        func letter(_ byte: UInt8) -> Bool { (97...122).contains(byte) }
        for start in bytes.indices {
            // A run of spaces before an unsigned number changes no matched
            // value. Skip those starts to avoid quadratic whitespace rescans.
            guard digit(bytes[start]) || bytes[start] == 46 || bytes[start] == 43 || bytes[start] == 45 else { continue }
            var index = start
            let negative = bytes[index] == 45
            if bytes[index] == 43 || bytes[index] == 45 { index += 1 }
            while index < bytes.count && bytes[index] == 32 { index += 1 }
            let numberStart = index
            var integerDigits = 0, fractionDigits = 0
            while index < bytes.count && digit(bytes[index]) {
                integerDigits += 1; index += 1
                guard integerDigits <= AuthoringContract.maximumNumericDigits else {
                    throw exhausted("Feature length numeric precision budget exceeded")
                }
            }
            if index < bytes.count && bytes[index] == 46 {
                index += 1
                while index < bytes.count && digit(bytes[index]) {
                    fractionDigits += 1; index += 1
                    guard integerDigits + fractionDigits <= AuthoringContract.maximumNumericDigits,
                          fractionDigits <= AuthoringContract.maximumFractionDigits else {
                        throw exhausted("Feature length numeric precision budget exceeded")
                    }
                }
            }
            guard integerDigits + fractionDigits > 0 else { continue }
            let numberEnd = index
            while index < bytes.count && bytes[index] == 32 { index += 1 }
            guard index + 1 < bytes.count, letter(bytes[index]), letter(bytes[index + 1]) else { continue }
            // JavaScript exec finds the first syntactic match, then validUnit
            // rejects its unit. It does not skip an unknown unit for a later one.
            let unitText = String(decoding: bytes[index..<(index + 2)], as: UTF8.self)
            guard let unit = FeatureLengthUnit(rawValue: unitText) else { throw invalid("Invalid feature length unit: " + unitText) }
            guard integerDigits + fractionDigits <= AuthoringContract.maximumNumericDigits,
                  fractionDigits <= AuthoringContract.maximumFractionDigits else {
                throw exhausted("Feature length numeric precision budget exceeded")
            }
            let number = String(decoding: bytes[numberStart..<numberEnd], as: UTF8.self)
            guard let magnitude = Double(number), magnitude.isFinite else { throw exhausted("Feature length numeric conversion overflow") }
            let value = negative ? -magnitude : magnitude
            guard abs(value) <= AuthoringContract.maximumLengthMagnitude else { throw exhausted("Feature length magnitude budget exceeded") }
            return (.init(value: value, unit: unit), false)
        }
        throw invalid("Invalid feature length")
    }
}
