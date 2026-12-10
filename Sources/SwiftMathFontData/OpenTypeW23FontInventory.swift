import SwiftMathModel

/// Byte-derived data over E's actual finite logical envelope. This is not a
/// prepared native snapshot, source projection, capability map or font fallback.
/// No initializer accepts caller-authored glyph/coverage records.
package struct OpenTypeW23FontInventory: Encodable, Sendable {
    package static let revision = "W23.C.raw-logical-font-inventory.v1"
    package static let maximumPhysicalGlyphs = 4096
    package let stage: String
    package let logicalMap, sourceRegistry: RegistryIdentity
    package let font: FontResource
    package let mathSHA256: SHA256Digest
    package let decoderRevision, devicePolicy: String
    package struct Scalar: Encodable, Sendable {
        package let logicalScalar: UInt32
        /// Nil means absent in this exact font's cmap, never a replacement glyph.
        package let glyph: GlyphID?
    }
    package let scalars: [Scalar]
    package let missingScalars: [UInt32]
    /// One entry per distinct physical base, in base-glyph order. Construction
    /// presence does not imply a sufficient variant/assembly for a request.
    package let verticalConstructions: [OpenTypeGlyphConstruction]
    /// Old E-selected automatic routing is separate from ordinary cmap meaning.
    package let inheritedAutomaticDelimiters: OpenTypeConstructionInventory
    package let physicalGlyphs: [GlyphID]
    package let workEntries: Int

    package init(data: OpenTypeFontData) throws {
        try self.init(data:data,profile:.openTypeW23)
    }

    /// Shared physical traversal; only package code chooses an exact E envelope.
    /// No caller-authored scalar set/map/coverage payload is accepted.
    package init(data: OpenTypeFontData, profile: LayoutProfile) throws {
        self = try FontDerivedCache.shared.value(FontDerivedKey("w23-inventory", data, profile.rawValue)) {
            try Self(uncached: data, profile: profile)
        }
    }

    private init(uncached data: OpenTypeFontData, profile: LayoutProfile) throws {
        stage = "byteDerivedOnlyNotNativePreparation"
        let selected: Set<UInt32>
        let selectedMap, selectedRegistry: RegistryIdentity
        switch profile {
        case .openTypeW23:
            selected = OpenTypeW23Contract.logicalScalars
            selectedMap = try OpenTypeW23Contract.logicalMapIdentity
            selectedRegistry = try W23Contract.sourceRegistry
        case .openTypeW24:
            selected = OpenTypeW24Contract.logicalScalars
            selectedMap = try OpenTypeW24Contract.logicalMapIdentity
            selectedRegistry = try W24Contract.sourceRegistry
        case .openTypeW25:
            selected = OpenTypeW25Contract.logicalScalars
            selectedMap = try OpenTypeW25Contract.logicalMapIdentity
            selectedRegistry = try W24Contract.sourceRegistry
        case .openTypeW25V5:
            selected = OpenTypeW26DotlessContract.logicalScalars
            selectedMap = try OpenTypeW26DotlessContract.logicalMapIdentity
            selectedRegistry = try W24Contract.sourceRegistry
        default: throw ContractError.invalid("Raw source inventory requires its exact selected profile")
        }
        // W23 itself is STIX-only; the W24-W26 envelopes also admit IBM Plex Math.
        guard let face = OpenTypeMathFace.of(data.resource), profile != .openTypeW23 || face == .stixTwo else {
            throw ContractError.invalid("W23 raw inventory requires the exact pinned STIX font/MATH identity")
        }
        let pinned = try face.font()
        guard data.resource == pinned, data.mathSHA256.hex == face.mathSHA256,
              data.decoderRevision == OpenTypeMathContract.decoderRevision, data.devicePolicy == OpenTypeMathContract.devicePolicy,
              data.rawDecoderRevision == OpenTypeMathDecoder.revision,
              data.rawMath.decoderRevision == data.rawDecoderRevision,
              data.rawMath.devicePolicy == "decodedRawUnappliedDesignUnits" else {
            throw ContractError.invalid("W23 raw inventory requires the exact pinned font/MATH identity")
        }
        guard !selected.isEmpty, selected.count <= 16_384 else {
            throw OpenTypeDecodeFailure.budget("W23 finite logical inventory")
        }
        var work = 0
        func charge(_ n: Int) throws {
            guard n >= 0, n <= 100_000-work else { throw OpenTypeDecodeFailure.budget("W23 raw inventory work") }
            work += n
        }
        var records: [Scalar] = [], missing: [UInt32] = [], physical = Set<GlyphID>()
        var bases = Set<GlyphID>()
        for scalar in selected.sorted() {
            try charge(1)
            do {
                let glyph = try data.glyph(for:scalar)
                records.append(.init(logicalScalar:scalar,glyph:glyph))
                bases.insert(glyph); physical.insert(glyph)
            } catch OpenTypeDecodeFailure.missing(_) {
                records.append(.init(logicalScalar:scalar,glyph:nil)); missing.append(scalar)
            }
        }
        let automatic = try OpenTypeConstructionInventory(data:data)
        physical.formUnion(automatic.glyphs)
        var constructions: [GlyphID: OpenTypeGlyphConstruction] = [:]
        func include(_ c: OpenTypeGlyphConstruction) throws {
            guard constructions[c.key.baseGlyph] == nil else { return }
            try charge(1+c.variants.count+(c.assembly?.parts.count ?? 0))
            constructions[c.key.baseGlyph] = c
            physical.insert(c.key.baseGlyph)
            for v in c.variants { physical.insert(v.glyph) }
            for p in c.assembly?.parts ?? [] { physical.insert(p.glyph) }
            guard physical.count <= min(Self.maximumPhysicalGlyphs,Int(pinned.glyphCount)) else {
                throw OpenTypeDecodeFailure.budget("W23 selected physical glyph closure")
            }
        }
        for scalar in automatic.constructions.keys.sorted() {
            if let c = automatic.constructions[scalar] { try include(c) }
        }
        for glyph in bases.sorted(by:{ $0.rawValue < $1.rawValue }) where constructions[glyph] == nil {
            try charge(1)
            if let c = try data.construction(of:glyph,direction:.vertical) { try include(c) }
        }
        logicalMap = selectedMap
        sourceRegistry = selectedRegistry
        font = data.resource; mathSHA256 = data.mathSHA256
        decoderRevision = data.decoderRevision; devicePolicy = data.devicePolicy
        scalars = records; missingScalars = missing; inheritedAutomaticDelimiters = automatic
        verticalConstructions = constructions.values.sorted { $0.key.baseGlyph.rawValue < $1.key.baseGlyph.rawValue }
        physicalGlyphs = physical.sorted { $0.rawValue < $1.rawValue }; workEntries = work
    }
}
