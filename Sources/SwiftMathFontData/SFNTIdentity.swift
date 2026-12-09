import SwiftMathModel

/// Bounded identity extraction for admitted standalone TrueType files.
/// This does not implement OpenType MATH, collections, variations or shaping.
package struct SFNTIdentity: Equatable, Sendable {
    package let unitsPerEm: UInt16
    package let glyphCount: UInt16

    package init(bytes: [UInt8]) throws {
        func u16(_ offset: Int) throws -> UInt16 {
            guard offset >= 0, offset <= bytes.count - 2 else {
                throw ContractError.invalid("Truncated sfnt UInt16")
            }
            return UInt16(bytes[offset]) << 8 | UInt16(bytes[offset + 1])
        }
        func u32(_ offset: Int) throws -> UInt32 {
            UInt32(try u16(offset)) << 16 | UInt32(try u16(offset + 2))
        }
        guard bytes.count >= 12, bytes.count <= 16_777_216, try u32(0) == 0x00010000 else {
            throw ContractError.invalid("Expected bounded standalone TrueType sfnt")
        }
        let count = Int(try u16(4))
        guard (1...128).contains(count), 12 + count * 16 <= bytes.count else {
            throw ContractError.invalid("Invalid sfnt table count")
        }
        var tables: [UInt32: Range<Int>] = [:]
        for i in 0..<count {
            let record = 12 + i * 16
            let tag = try u32(record)
            let offset = Int(try u32(record + 8)), length = Int(try u32(record + 12))
            guard offset >= 12 + count * 16, offset <= bytes.count,
                  length <= bytes.count - offset,
                  tables.updateValue(offset..<(offset + length), forKey: tag) == nil else {
                throw ContractError.invalid("Invalid or duplicate sfnt table extent")
            }
        }
        let nonempty = tables.values.filter { !$0.isEmpty }.sorted { $0.lowerBound < $1.lowerBound }
        for pair in zip(nonempty, nonempty.dropFirst()) {
            guard pair.0.upperBound <= pair.1.lowerBound else {
                throw ContractError.invalid("Overlapping sfnt tables")
            }
        }
        guard let head = tables[0x68656164], head.count >= 54,
              let maxp = tables[0x6d617870], maxp.count >= 6,
              try u32(head.lowerBound + 12) == 0x5f0f3cf5 else {
            throw ContractError.invalid("Missing or malformed sfnt head/maxp")
        }
        unitsPerEm = try u16(head.lowerBound + 18)
        glyphCount = try u16(maxp.lowerBound + 4)
        guard (16...16_384).contains(unitsPerEm), glyphCount > 0 else {
            throw ContractError.invalid("Invalid sfnt units or glyph count")
        }
    }
}
