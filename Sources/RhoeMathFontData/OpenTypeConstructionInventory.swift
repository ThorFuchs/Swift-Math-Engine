import RhoeMathModel

/// Finite O3 physical closure derived from the shared logical routing and actual
/// byte-derived constructions. A glyph in the font is not automatically in it.
public struct OpenTypeConstructionInventory: Encodable, Sendable {
    public let constructions: [UInt32: OpenTypeGlyphConstruction]
    public let glyphs: [GlyphID]
    private let membership: [OpenTypeConstructionKey: Set<GlyphID>]

    package init(data: OpenTypeFontData, allowMissing: Bool = false) throws {
        guard OpenTypeMathContract.delimiterSemanticScalars.count == 14 else {
            throw OpenTypeDecodeFailure.invalid("changed O3 delimiter preparation scope")
        }
        var constructions: [UInt32: OpenTypeGlyphConstruction] = [:]
        var membership: [OpenTypeConstructionKey: Set<GlyphID>] = [:]
        var all = Set<GlyphID>()
        for scalar in OpenTypeMathContract.delimiterSemanticScalars.sorted() {
            let lookup = try OpenTypeMathContract.delimiterConstructionScalar(for: scalar)
            let base: GlyphID
            do { base = try data.glyph(for: lookup) }
            catch OpenTypeDecodeFailure.missing where allowMissing { continue }
            guard let c = try data.construction(of: base, direction: .vertical) else {
                if allowMissing { continue }
                throw OpenTypeDecodeFailure.missing("O3 delimiter construction")
            }
            var physical: Set<GlyphID> = [base]
            physical.formUnion(c.variants.map(\.glyph))
            physical.formUnion(c.assembly?.parts.map(\.glyph) ?? [])
            all.formUnion(physical)
            guard all.count <= 4096 else { throw OpenTypeDecodeFailure.budget("O3 physical preparation closure") }
            constructions[scalar] = c; membership[c.key] = physical
        }
        self.constructions = constructions; self.membership = membership
        glyphs = all.sorted { $0.rawValue < $1.rawValue }
    }

    package func contains(_ glyph: GlyphID, in key: OpenTypeConstructionKey) -> Bool {
        membership[key]?.contains(glyph) == true
    }

    private enum CodingKeys: String, CodingKey { case revision, constructions, glyphs }
    public func encode(to encoder: any Encoder) throws {
        struct Entry: Encodable {
            let logicalScalar: UInt32
            let construction: OpenTypeGlyphConstruction
        }
        var container = encoder.container(keyedBy:CodingKeys.self)
        try container.encode("W19.C.construction-inventory.v1",forKey:.revision)
        try container.encode(constructions.keys.sorted().map { Entry(logicalScalar:$0,construction:constructions[$0]!) },forKey:.constructions)
        try container.encode(glyphs,forKey:.glyphs)
    }
}
