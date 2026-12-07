import RhoeMathModel

/// The numeric prefix consumed by JavaScript parseFloat in the pinned source.
/// Scanning is linear and bounded by the request's retained token work.
enum ArrayStretchSyntax {
    static func parse(_ text: String) throws -> Double {
        let scalars = text.unicodeScalars
        var start = scalars.startIndex
        func whitespace(_ value: UInt32) -> Bool {
            (9...13).contains(value) || value == 32 || value == 0xa0 || value == 0x1680
                || (0x2000...0x200a).contains(value) || value == 0x2028 || value == 0x2029
                || value == 0x202f || value == 0x205f || value == 0x3000 || value == 0xfeff
        }
        while start < scalars.endIndex && whitespace(scalars[start].value) { start = scalars.index(after: start) }
        let bytes = Array(String(scalars[start...]).utf8)
        func digit(_ byte: UInt8) -> Bool { (48...57).contains(byte) }
        var index = 0
        if index < bytes.count && (bytes[index] == 43 || bytes[index] == 45) { index += 1 }
        var digits = 0
        while index < bytes.count && digit(bytes[index]) { digits += 1; index += 1 }
        if index < bytes.count && bytes[index] == 46 {
            index += 1
            while index < bytes.count && digit(bytes[index]) { digits += 1; index += 1 }
        }
        guard digits > 0 else { throw ContractError.invalid("Invalid arraystretch") }
        let mantissaEnd = index
        if index < bytes.count && (bytes[index] == 101 || bytes[index] == 69) {
            index += 1
            if index < bytes.count && (bytes[index] == 43 || bytes[index] == 45) { index += 1 }
            let exponentStart = index
            while index < bytes.count && digit(bytes[index]) { index += 1 }
            if index == exponentStart { index = mantissaEnd }
        }
        guard let value = Double(String(decoding: bytes[..<index], as: UTF8.self)), value.isFinite, value > 0 else {
            throw ContractError.invalid("Invalid arraystretch")
        }
        guard value <= AuthoringContract.maximumLengthMagnitude else { throw ContractError.limitExceeded("Arraystretch magnitude") }
        return value
    }
}
