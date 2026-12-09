// C16 production-owned transfer of reviewed P15 source; no Research target dependency.
// Original: 6f91b574a6e963d6d570ea3d0a3454f7c95066ef:Research/Performance/P15/OpenTypeMath/Prototype/Sources/OpenTypeMathPrototype/MathRecords.swift
// Original SHA256: 20b8ccedcf7215c495d2ae0241eb3479f77f73749315fca3fd7dfc89f9b53da8
import Foundation
// Raw design-unit data/provenance. No scaling or correction application occurs.
package struct OpenTypeRawDeviceRecord: Encodable, Equatable, Sendable {
    package let offset, format, first, last: Int
    package let packedWords, deltas: [Int]
}
package struct OpenTypeRawMathValue: Encodable, Equatable, Sendable {
    package let value, parentOffset, recordOffset, deviceRelativeOffset: Int
    package let device: OpenTypeRawDeviceRecord?
}
package struct OpenTypeRawCoverage: Encodable, Equatable, Sendable {
    package let offset, format: Int
    package let glyphs: [Int]
}
package struct OpenTypeRawConstants: Encodable, Sendable {
    package let scalar: [String: Int]
    package let values: [String: OpenTypeRawMathValue]
}
package struct OpenTypeRawGlyphValue: Encodable, Sendable {
    package let glyph: Int
    package let value: OpenTypeRawMathValue
}
package struct OpenTypeRawValueInfo: Encodable, Sendable {
    package let coverage: OpenTypeRawCoverage
    package let records: [OpenTypeRawGlyphValue]
}
package struct OpenTypeRawMathKern: Encodable, Sendable {
    package let offset: Int
    package let correctionHeights, kernValues: [OpenTypeRawMathValue]
}
package struct OpenTypeRawGlyphKerns: Encodable, Sendable {
    package let glyph: Int
    package let corners: [String: OpenTypeRawMathKern]
}
package struct OpenTypeRawKernInfo: Encodable, Sendable {
    package let coverage: OpenTypeRawCoverage
    package let records: [OpenTypeRawGlyphKerns]
}
package struct OpenTypeRawGlyphInfo: Encodable, Sendable {
    package let italics, topAccent: OpenTypeRawValueInfo?
    package let extendedShape: OpenTypeRawCoverage?
    package let kern: OpenTypeRawKernInfo?
}
package struct OpenTypeRawVariant: Encodable, Sendable { package let glyph, advance: Int }
package struct OpenTypeRawAssemblyPart: Encodable, Sendable {
    package let glyph, startConnector, endConnector, fullAdvance, flags: Int
}
package struct OpenTypeRawAssembly: Encodable, Sendable {
    package let offset: Int
    package let italics: OpenTypeRawMathValue
    package let parts: [OpenTypeRawAssemblyPart]
    /// Raw wire data can decode while assembly geometry remains unqualified.
    package let connectorExceedsFullAdvanceParts: [Int]
    package let layoutStatus: String
}
package struct OpenTypeRawConstruction: Encodable, Sendable {
    package let glyph, offset: Int
    package let variants: [OpenTypeRawVariant]
    package let assembly: OpenTypeRawAssembly?
}
package struct OpenTypeRawVariants: Encodable, Sendable {
    package let minConnectorOverlap: Int
    package let verticalCoverage, horizontalCoverage: OpenTypeRawCoverage?
    package let vertical, horizontal: [OpenTypeRawConstruction]
}
package struct OpenTypeRawMathTable: Encodable, Sendable {
    package let version: String
    package let constants: OpenTypeRawConstants
    package let glyphInfo: OpenTypeRawGlyphInfo?
    package let variants: OpenTypeRawVariants?
    package let devicePolicy, decoderRevision: String
}
