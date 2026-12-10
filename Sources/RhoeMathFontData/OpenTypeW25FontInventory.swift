import RhoeMathModel

/// Exact E25 logical selection with raw physical/attachment proof. This does not
/// assert source acceptance, sufficient stretch or a successful native outline.
public struct OpenTypeW25FontInventory: Encodable, Sendable {
    public static let revision = "W25.C.raw-logical-font-inventory.structural.v1"
    public let stage = "byteDerivedOnlyNotNativePreparation"
    public let logicalMap, sourceRegistry: RegistryIdentity
    public let font: FontResource
    public let mathSHA256: SHA256Digest
    public let decoderRevision, devicePolicy: String
    public let scalars: [OpenTypeW23FontInventory.Scalar]
    public let missingScalars: [UInt32]
    public let verticalConstructions, horizontalConstructions: [OpenTypeGlyphConstruction]
    public let inheritedAutomaticDelimiters: OpenTypeConstructionInventory
    public let physicalGlyphs: [GlyphID]
    public let workEntries: Int
    public struct Accent: Encodable, Sendable {
        public let logicalScalar: UInt32
        public let glyph: GlyphID?
        public let topAttachment: FontDesignUnits?
        public let hasHorizontalConstruction: Bool
    }
    public let accents: [Accent]

    public init(data: OpenTypeFontData) throws {
        try self.init(data:data,profile:.openTypeW25)
    }

    /// Historical callers retain the exact W25 envelope. Only the explicit
    /// E successor selects its additive logical map; physical recipes stay W25.
    package init(data: OpenTypeFontData, profile: LayoutProfile, custom: Bool = false) throws {
        guard profile == .openTypeW25 || profile == .openTypeW25V5 else {
            throw ContractError.invalid("Structural inventory requires its exact selected envelope")
        }
        let raw = try OpenTypeW23FontInventory(data:data,profile:profile,custom:custom)
        var physical = Set(raw.physicalGlyphs), horizontal: [OpenTypeGlyphConstruction] = []
        var records: [Accent] = [], work = raw.workEntries, seen = Set<GlyphID>()
        let byScalar = Dictionary(uniqueKeysWithValues:raw.scalars.map { ($0.logicalScalar,$0) })
        for scalar in OpenTypeW25Contract.accentScalars.sorted() {
            guard work < 100_000 else { throw OpenTypeDecodeFailure.budget("W25 physical accent work") }
            work += 1
            guard let entry = byScalar[scalar] else { throw ContractError.invalid("W25 accent outside selected logical inventory") }
            guard let glyph = entry.glyph else {
                records.append(.init(logicalScalar:scalar,glyph:nil,topAttachment:nil,hasHorizontalConstruction:false))
                continue
            }
            let construction = try data.construction(of:glyph,direction:.horizontal)
            records.append(try .init(logicalScalar:scalar,glyph:glyph,
                topAttachment:data.topAccentAttachment(of:glyph),hasHorizontalConstruction:construction != nil))
            if let c = construction, seen.insert(glyph).inserted {
                let count = 1+c.variants.count+(c.assembly?.parts.count ?? 0)
                guard count <= 100_000-work else { throw OpenTypeDecodeFailure.budget("W25 horizontal construction work") }
                work += count; horizontal.append(c)
                physical.insert(c.key.baseGlyph); physical.formUnion(c.variants.map(\.glyph))
                physical.formUnion(c.assembly?.parts.map(\.glyph) ?? [])
                guard physical.count <= OpenTypeW23FontInventory.maximumPhysicalGlyphs else {
                    throw OpenTypeDecodeFailure.budget("W25 selected physical closure")
                }
            }
        }
        logicalMap = raw.logicalMap; sourceRegistry = raw.sourceRegistry
        font = raw.font; mathSHA256 = raw.mathSHA256
        decoderRevision = raw.decoderRevision; devicePolicy = raw.devicePolicy
        scalars = raw.scalars; missingScalars = raw.missingScalars
        verticalConstructions = raw.verticalConstructions
        horizontalConstructions = horizontal.sorted { $0.key.baseGlyph.rawValue < $1.key.baseGlyph.rawValue }
        inheritedAutomaticDelimiters = raw.inheritedAutomaticDelimiters
        physicalGlyphs = physical.sorted { $0.rawValue < $1.rawValue }; workEntries = work
        accents = records
    }
}
