// C16 production-owned transfer of reviewed P15 source; no Research target dependency.
// Original: 6f91b574a6e963d6d570ea3d0a3454f7c95066ef:Research/Performance/P15/OpenTypeMath/Prototype/Sources/OpenTypeMathPrototype/MathRecords.swift
// Original SHA256: 20b8ccedcf7215c495d2ae0241eb3479f77f73749315fca3fd7dfc89f9b53da8
import Foundation
// Raw design-unit data/provenance. No scaling or correction application occurs.
public struct OpenTypeRawDeviceRecord: Encodable, Equatable, Sendable {
    public let offset, format, first, last: Int
    public let packedWords, deltas: [Int]
}
public struct OpenTypeRawMathValue: Encodable, Equatable, Sendable {
    public let value, parentOffset, recordOffset, deviceRelativeOffset: Int
    public let device: OpenTypeRawDeviceRecord?
}
public struct OpenTypeRawCoverage: Encodable, Equatable, Sendable {
    public let offset, format: Int
    public let glyphs: [Int]
}
public struct OpenTypeRawConstants: Encodable, Sendable {
    public let scalar: [String: Int]
    public let values: [String: OpenTypeRawMathValue]
}
public struct OpenTypeRawGlyphValue: Encodable, Sendable {
    public let glyph: Int
    public let value: OpenTypeRawMathValue
}
public struct OpenTypeRawValueInfo: Encodable, Sendable {
    public let coverage: OpenTypeRawCoverage
    public let records: [OpenTypeRawGlyphValue]
}
public struct OpenTypeRawMathKern: Encodable, Sendable {
    public let offset: Int
    public let correctionHeights, kernValues: [OpenTypeRawMathValue]
}
public struct OpenTypeRawGlyphKerns: Encodable, Sendable {
    public let glyph: Int
    public let corners: [String: OpenTypeRawMathKern]
}
public struct OpenTypeRawKernInfo: Encodable, Sendable {
    public let coverage: OpenTypeRawCoverage
    public let records: [OpenTypeRawGlyphKerns]
}
public struct OpenTypeRawGlyphInfo: Encodable, Sendable {
    public let italics, topAccent: OpenTypeRawValueInfo?
    public let extendedShape: OpenTypeRawCoverage?
    public let kern: OpenTypeRawKernInfo?
}
public struct OpenTypeRawVariant: Encodable, Sendable { public let glyph, advance: Int }
public struct OpenTypeRawAssemblyPart: Encodable, Sendable {
    public let glyph, startConnector, endConnector, fullAdvance, flags: Int
}
public struct OpenTypeRawAssembly: Encodable, Sendable {
    public let offset: Int
    public let italics: OpenTypeRawMathValue
    public let parts: [OpenTypeRawAssemblyPart]
    /// Raw wire data can decode while assembly geometry remains unqualified.
    public let connectorExceedsFullAdvanceParts: [Int]
    public let layoutStatus: String
}
public struct OpenTypeRawConstruction: Encodable, Sendable {
    public let glyph, offset: Int
    public let variants: [OpenTypeRawVariant]
    public let assembly: OpenTypeRawAssembly?
}
public struct OpenTypeRawVariants: Encodable, Sendable {
    public let minConnectorOverlap: Int
    public let verticalCoverage, horizontalCoverage: OpenTypeRawCoverage?
    public let vertical, horizontal: [OpenTypeRawConstruction]
}
public struct OpenTypeRawMathTable: Encodable, Sendable {
    public let version: String
    public let constants: OpenTypeRawConstants
    public let glyphInfo: OpenTypeRawGlyphInfo?
    public let variants: OpenTypeRawVariants?
    public let devicePolicy, decoderRevision: String
}
