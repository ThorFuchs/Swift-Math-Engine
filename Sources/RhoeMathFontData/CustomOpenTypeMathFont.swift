import Foundation
import SwiftMathDigest
import RhoeMathModel

/// Byte-derived identity and validated MATH data for an explicitly supplied face.
/// No decoded record or caller-supplied glyph map can replace the source bytes.
package struct CustomOpenTypeMathFont: Sendable {
    package let identity: OpenTypeMathResourceIdentity
    package let data: OpenTypeFontData

    package init(bytes: Data) throws {
        guard !bytes.isEmpty, bytes.count <= OpenTypeDecodeLimits.maximumFontBytes else {
            throw OpenTypeDecodeFailure.budget("custom font bytes")
        }
        guard Digest.hex(Digest.sha256(Array(OpenTypeMathResourceIdentity.customManifest.utf8))) == OpenTypeMathResourceIdentity.customManifestSHA256 else {
            throw OpenTypeDecodeFailure.invalid("custom resource contract identity")
        }
        let raw = Array(bytes)
        let sfnt = try OpenTypeSFNT(bytes: raw)
        let name = try Self.postScriptName(sfnt.table("name"))
        let fontHash = try SHA256Digest(Digest.hex(Digest.sha256(raw)))
        let mathHash = try SHA256Digest(Digest.hex(Digest.sha256(sfnt.table("MATH"))))
        let resource = try FontResource(id: FontID(rawValue: "custom-math/sha256/" + fontHash.hex), binarySHA256: fontHash,
            faceIndex: 0, postScriptName: name, glyphCount: UInt32(sfnt.glyphCount), unitsPerEm: UInt16(sfnt.unitsPerEm))
        let decoded = try OpenTypeFontData(bytes: raw, resource: resource, mathSHA256: mathHash)
        try Self.requireDesignUnitMath(decoded.rawMath)
        identity = try .custom(font: resource, mathSHA256: mathHash)
        data = decoded
    }

    /// The current layout consumes design units and has no device-table evaluator.
    /// Reject such records instead of silently ignoring size-specific corrections.
    private static func requireDesignUnitMath(_ math: OpenTypeRawMathTable) throws {
        var values = Array(math.constants.values.values)
        values += (math.glyphInfo?.italics?.records ?? []).map(\.value)
        values += (math.glyphInfo?.topAccent?.records ?? []).map(\.value)
        for record in math.glyphInfo?.kern?.records ?? [] {
            for corner in record.corners.values { values += corner.correctionHeights + corner.kernValues }
        }
        for construction in (math.variants?.vertical ?? []) + (math.variants?.horizontal ?? []) {
            if let assembly = construction.assembly { values.append(assembly.italics) }
        }
        guard values.allSatisfy({ $0.deviceRelativeOffset == 0 }) else {
            throw OpenTypeDecodeFailure.unsupported("MATH device adjustments are not implemented")
        }
    }

    private static func postScriptName(_ bytes: [UInt8]) throws -> String {
        let r = OpenTypeCheckedReader(bytes: bytes)
        let format = try r.u16(0), count = try r.u16(2), strings = try r.u16(4)
        guard (0...1).contains(format), count <= 4096 else { throw OpenTypeDecodeFailure.unsupported("font name table format/count") }
        try r.span(6, otMultiply(count, 12))
        try otRequire(strings >= 6 + count * 12, "font name storage offset")
        var choices: [(Int, Int, String)] = []
        for index in 0..<count {
            let p = 6 + index * 12
            let platform = try r.u16(p), encoding = try r.u16(p + 2), language = try r.u16(p + 4)
            guard try r.u16(p + 6) == 6 else { continue }
            let length = try r.u16(p + 8), offset = try otAdd(strings, r.u16(p + 10))
            try r.span(offset, length)
            let value: String?
            let rank: Int
            if platform == 3 && (encoding == 1 || encoding == 10) {
                guard length % 2 == 0 else { throw OpenTypeDecodeFailure.invalid("odd UTF-16 font name") }
                value = String(data: Data(bytes[offset..<(offset + length)]), encoding: .utf16BigEndian)
                rank = language == 0x0409 ? 0 : 1
            } else if platform == 0 {
                guard length % 2 == 0 else { throw OpenTypeDecodeFailure.invalid("odd UTF-16 font name") }
                value = String(data: Data(bytes[offset..<(offset + length)]), encoding: .utf16BigEndian)
                rank = 2
            } else if platform == 1 && encoding == 0 {
                value = String(bytes: bytes[offset..<(offset + length)], encoding: .ascii)
                rank = 3
            } else { continue }
            if let value, !value.isEmpty, value.utf8.count <= 127,
               value.utf8.allSatisfy({ (33...126).contains($0) && ![40, 41, 47, 60, 62, 91, 93, 123, 125, 37].contains($0) }) {
                choices.append((rank, index, value))
            }
        }
        guard let value = choices.sorted(by: { ($0.0, $0.1) < ($1.0, $1.1) }).first?.2 else {
            throw OpenTypeDecodeFailure.missing("valid PostScript font name")
        }
        return value
    }
}
