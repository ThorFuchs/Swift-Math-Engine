import SwiftMathModel

package enum OpenTypeConstructionDirection: String, Encodable, Hashable, Sendable {
    case vertical, horizontal
}

/// Physical data key, independent of logical Unicode/source-node identity.
package struct OpenTypeConstructionKey: Encodable, Hashable, Sendable {
    package let font: FontResource
    package let mathSHA256: SHA256Digest
    package let baseGlyph: GlyphID
    package let direction: OpenTypeConstructionDirection
    /// The face's errata revision when they correct this construction.
    package var errataRevision: String? = nil
}

package struct OpenTypeGlyphVariant: Encodable, Sendable {
    package let glyph: GlyphID
    package let advance: FontDesignUnits
    package let italicCorrection: FontDesignUnits?
}

package struct OpenTypeGlyphAssemblyPart: Encodable, Sendable {
    package let glyph: GlyphID
    package let startConnector, endConnector, fullAdvance: FontDesignUnits
    package let isExtender: Bool
}

package struct OpenTypeGlyphAssembly: Encodable, Sendable {
    package let italicCorrection: FontDesignUnits
    /// Original order: bottom to top vertically, left to right horizontally.
    package let parts: [OpenTypeGlyphAssemblyPart]
}

/// Trusted immutable data from the verified font, never decoded from an evidence
/// record. Internal initializers also support malformed-table unit controls.
package struct OpenTypeGlyphConstruction: Encodable, Sendable {
    package let key: OpenTypeConstructionKey
    package let minimumConnectorOverlap: FontDesignUnits
    package let variants: [OpenTypeGlyphVariant]
    package let assembly: OpenTypeGlyphAssembly?
}

extension OpenTypeFontData {
    /// Byte-derived access does not activate a glyph in a prepared native profile.
    /// The raw decoder has already checked offsets, coverage, counts and flags.
    /// The face's errata (OpenTypeMathErrata) correct the assembly's extender flags.
    package func construction(of glyph: GlyphID, direction: OpenTypeConstructionDirection) throws -> OpenTypeGlyphConstruction? {
        try construction(of: glyph, direction: direction, correcting: true)
    }

    /// The construction exactly as the font's bytes state it, for checks against
    /// recorded inventories.
    package func rawConstruction(of glyph: GlyphID, direction: OpenTypeConstructionDirection) throws -> OpenTypeGlyphConstruction? {
        try construction(of: glyph, direction: direction, correcting: false)
    }

    private func construction(of glyph: GlyphID, direction: OpenTypeConstructionDirection,
                              correcting: Bool) throws -> OpenTypeGlyphConstruction? {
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
        let corrected = correcting ? extenderCorrections[direction]?[raw.glyph] : nil
        let assembly = try raw.assembly.map { raw -> OpenTypeGlyphAssembly in
            guard raw.connectorExceedsFullAdvanceParts.isEmpty else {
                throw OpenTypeDecodeFailure.invalid("construction connector exceeds full advance")
            }
            let parts = try raw.parts.enumerated().map { index, part in
                try OpenTypeGlyphAssemblyPart(glyph: GlyphID(rawValue: UInt16(part.glyph)),
                    startConnector: FontDesignUnits(Double(part.startConnector)),
                    endConnector: FontDesignUnits(Double(part.endConnector)),
                    fullAdvance: FontDesignUnits(Double(part.fullAdvance)), isExtender: corrected?[index] ?? (part.flags == 1))
            }
            return try .init(italicCorrection: FontDesignUnits(Double(raw.italics.value)), parts: parts)
        }
        return try .init(key: .init(font: resource, mathSHA256: mathSHA256, baseGlyph: glyph, direction: direction,
                                    errataRevision: corrected == nil ? nil : errataRevision),
            minimumConnectorOverlap: FontDesignUnits(Double(table.minConnectorOverlap)), variants: variants, assembly: assembly)
    }
}
