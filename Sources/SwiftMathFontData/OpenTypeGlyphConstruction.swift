import SwiftMathModel

public enum OpenTypeConstructionDirection: String, Encodable, Hashable, Sendable {
    case vertical, horizontal
}

/// Physical data key, independent of logical Unicode/source-node identity.
public struct OpenTypeConstructionKey: Encodable, Hashable, Sendable {
    public let font: FontResource
    public let mathSHA256: SHA256Digest
    public let baseGlyph: GlyphID
    public let direction: OpenTypeConstructionDirection
}

public struct OpenTypeGlyphVariant: Encodable, Sendable {
    public let glyph: GlyphID
    public let advance: FontDesignUnits
    public let italicCorrection: FontDesignUnits?
}

public struct OpenTypeGlyphAssemblyPart: Encodable, Sendable {
    public let glyph: GlyphID
    public let startConnector, endConnector, fullAdvance: FontDesignUnits
    public let isExtender: Bool
}

public struct OpenTypeGlyphAssembly: Encodable, Sendable {
    public let italicCorrection: FontDesignUnits
    /// Original order: bottom to top vertically, left to right horizontally.
    public let parts: [OpenTypeGlyphAssemblyPart]
}

/// Trusted immutable data from the verified font, never decoded from an evidence
/// record. Internal initializers also support malformed-table unit controls.
public struct OpenTypeGlyphConstruction: Encodable, Sendable {
    public let key: OpenTypeConstructionKey
    public let minimumConnectorOverlap: FontDesignUnits
    public let variants: [OpenTypeGlyphVariant]
    public let assembly: OpenTypeGlyphAssembly?
}

extension OpenTypeFontData {
    /// Byte-derived access does not activate a glyph in a prepared native profile.
    /// The raw decoder has already checked offsets, coverage, counts and flags.
    public func construction(of glyph: GlyphID, direction: OpenTypeConstructionDirection) throws -> OpenTypeGlyphConstruction? {
        guard glyph.rawValue > 0, glyph.rawValue < resource.glyphCount else {
            throw OpenTypeDecodeFailure.missing("construction glyph")
        }
        guard let table = rawMath.variants else { return nil }
        let records = direction == .vertical ? table.vertical : table.horizontal
        var low = 0, high = records.count
        while low < high {
            let mid = low + (high - low) / 2
            if records[mid].glyph < Int(glyph.rawValue) { low = mid + 1 } else { high = mid }
        }
        guard low < records.count, records[low].glyph == Int(glyph.rawValue) else { return nil }
        let raw = records[low]
        guard raw.variants.count <= OpenTypeStretchLimits.maximumVariants else {
            throw OpenTypeDecodeFailure.budget("typed construction variants")
        }
        var variants: [OpenTypeGlyphVariant] = []
        for record in raw.variants {
            let id = GlyphID(rawValue: UInt16(record.glyph))
            guard record.advance > 0 else { throw OpenTypeDecodeFailure.invalid("nonpositive construction variant") }
            variants.append(try .init(glyph: id, advance: FontDesignUnits(Double(record.advance)),
                                      italicCorrection: italicCorrection(of: id)))
        }
        let assembly = try raw.assembly.map { raw -> OpenTypeGlyphAssembly in
            guard raw.connectorExceedsFullAdvanceParts.isEmpty else {
                throw OpenTypeDecodeFailure.invalid("construction connector exceeds full advance")
            }
            let parts = try raw.parts.map { part in
                try OpenTypeGlyphAssemblyPart(glyph: GlyphID(rawValue: UInt16(part.glyph)),
                    startConnector: FontDesignUnits(Double(part.startConnector)),
                    endConnector: FontDesignUnits(Double(part.endConnector)),
                    fullAdvance: FontDesignUnits(Double(part.fullAdvance)), isExtender: part.flags == 1)
            }
            return try .init(italicCorrection: FontDesignUnits(Double(raw.italics.value)), parts: parts)
        }
        return try .init(key: .init(font: resource, mathSHA256: mathSHA256, baseGlyph: glyph, direction: direction),
            minimumConnectorOverlap: FontDesignUnits(Double(table.minConnectorOverlap)), variants: variants, assembly: assembly)
    }
}
