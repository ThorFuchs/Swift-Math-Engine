import Foundation
import RhoeMathModel

/// Immutable native observations plus byte-derived MATH. Public construction from
/// decoded tables/JSON is intentionally unavailable; the Apple owner creates it.
public struct PreparedOpenTypeMetrics: Sendable {
    public static let revision = OpenTypeMathContract.metricsRevision
    public let metricsRevision: String
    public let layoutPolicy: String
    public let profile: LayoutProfile
    public let ownerIdentity: UUID
    public let identity: OpenTypeMathResourceIdentity
    public let closure: FontClosure
    public let data: OpenTypeFontData
    public let scriptPercentage, scriptScriptPercentage: MathPercentage
    private let glyphs: [UInt32: OpenTypeGlyphMeasurement]
    public let constructionInventory: OpenTypeConstructionInventory?
    public let commonInventory: OpenTypeW23FontInventory?
    public let everydayInventory: OpenTypeW24FontInventory?
    public let structuralInventory: OpenTypeW25FontInventory?
    public let physicalAccentRoles: OpenTypeAccentRoleInventory?
    public let decorationRoles: OpenTypeDecorationRoleInventory?
    private let physicalGlyphs: [GlyphID: OpenTypeGlyphMeasurement]
    private let commonConstructions: [GlyphID: OpenTypeGlyphConstruction]
    private let horizontalConstructions: [GlyphID: OpenTypeGlyphConstruction]

    package init(identity: OpenTypeMathResourceIdentity, closure: FontClosure, data: OpenTypeFontData, ownerIdentity: UUID,
                 glyphs: [UInt32: OpenTypeGlyphMeasurement], profile: LayoutProfile = .openTypeO1,
                 physicalGlyphs: [GlyphID: OpenTypeGlyphMeasurement] = [:], accentRoles: OpenTypeAccentRoleInventory? = nil,
                 decorationRoles: OpenTypeDecorationRoleInventory? = nil) throws {
        metricsRevision = try OpenTypeMathContract.metricsRevision(for:profile)
        layoutPolicy = try OpenTypeMathContract.layoutPolicy(for:profile)
        self.profile = profile
        let custom = identity.isCustom && profile == .openTypeMacroSharedV15
        let selected: OpenTypeMathResourceIdentity
        if (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) { selected = try OpenTypeW26DotlessContract.resources }
        else if profile == .openTypeW25V4 { selected = try OpenTypeW26DecorationContract.resources }
        else if profile == .openTypeW25V3 { selected = try OpenTypeW26AccentContract.resources }
        else if profile == .openTypeW25V2 { selected = try OpenTypeW26Contract.resources }
        else if profile == .openTypeW25 { selected = try .stixW25() }
        else if (profile == .openTypeW24 || profile == .openTypeMacroSymbolsV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroStructuresV1 || (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1)))) { selected = try .stixW24() }
        else if profile == .openTypeW23 { selected = try .stixW23() }
        else { selected = try profile == .openTypeO3 ? .stixO3() : .stixO1() }
        let common = try profile == .openTypeW23 ? OpenTypeW23FontInventory(data:data) : nil
        let everyday = try (profile == .openTypeW24 || profile == .openTypeMacroSymbolsV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroStructuresV1 || (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1)))) ? OpenTypeW24FontInventory(data:data) : nil
        let structural = try (profile == .openTypeW25 || profile == .openTypeW25V2 || profile == .openTypeW25V3 || profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15)))))))))))))))) ? OpenTypeW25FontInventory(data:data,profile:(profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) ? .openTypeW25V5:.openTypeW25, custom: custom) : nil
        let selectedScalars = common?.scalars ?? everyday?.scalars ?? structural?.scalars
        let expectedScalars = selectedScalars.map { Set($0.filter { $0.glyph != nil }.map(\.logicalScalar)) }
            ?? OpenTypeMathContract.semanticScalars
        guard (identity == selected || custom), closure.resolution == .openTypeMath(identity),
              closure.fonts == [identity.font], closure.stage == .observed,
              data.resource == identity.font, data.mathSHA256 == identity.mathSHA256,
              data.decoderRevision == identity.decoderRevision,
              data.rawDecoderRevision == OpenTypeMathDecoder.revision,
              data.rawMath.decoderRevision == data.rawDecoderRevision,
              data.rawMath.devicePolicy == "decodedRawUnappliedDesignUnits",
              data.devicePolicy == identity.devicePolicy,
              Set(glyphs.keys) == expectedScalars,
              (custom ? (accentRoles.map { $0.gsub.font == identity.font && $0.gsub.mathSHA256 == identity.mathSHA256 } ?? true) : (profile == .openTypeW25V3 || profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15)))))))))))))))) == (accentRoles != nil)),
              (custom ? (decorationRoles.map { $0.constructions.values.allSatisfy { $0.key.font == identity.font && $0.key.mathSHA256 == identity.mathSHA256 } } ?? false) : (profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15)))))))))))))))) == (decorationRoles != nil)) else {
            throw ContractError.invalid("OpenType prepared snapshot identity/closure/coverage mismatch")
        }
        for (scalar, measurement) in glyphs {
            guard measurement.glyph == (try data.glyph(for: scalar)),
                  measurement.advance == (try data.advance(of: measurement.glyph)) else {
                throw ContractError.invalid("OpenType prepared glyph/data identity mismatch")
            }
        }
        let inventory = try profile == .openTypeO3 ? OpenTypeConstructionInventory(data: data) : nil
        if let inventory {
            var expected = Set(inventory.glyphs); expected.formUnion(glyphs.values.map(\.glyph))
            guard Set(physicalGlyphs.keys) == expected else { throw ContractError.invalid("O3 physical closure mismatch") }
            for (id, measurement) in physicalGlyphs {
                guard measurement.glyph == id, measurement.advance == (try data.advance(of: id)) else {
                    throw ContractError.invalid("O3 physical measurement identity mismatch")
                }
            }
        } else if let expectedPhysical = common?.physicalGlyphs ?? everyday?.physicalGlyphs ?? structural?.physicalGlyphs {
            guard Set(physicalGlyphs.keys) == Set(expectedPhysical+(accentRoles?.physicalGlyphs ?? [])+(decorationRoles?.physicalGlyphs ?? [])) else {
                throw ContractError.invalid("W23 physical closure mismatch")
            }
            for (id, measurement) in physicalGlyphs {
                guard measurement.glyph == id, measurement.advance == (try data.advance(of:id)) else {
                    throw ContractError.invalid("W23 physical measurement identity mismatch")
                }
            }
            for measurement in glyphs.values {
                guard let physical = physicalGlyphs[measurement.glyph],
                      physical.advance == measurement.advance, physical.inkX == measurement.inkX,
                      physical.inkY == measurement.inkY, physical.inkWidth == measurement.inkWidth,
                      physical.inkHeight == measurement.inkHeight else {
                    throw ContractError.invalid("W23 semantic/physical observation mismatch")
                }
            }
        } else if !physicalGlyphs.isEmpty { throw ContractError.invalid("Physical construction payload in old profile") }
        scriptPercentage = try data.percentage(.script)
        scriptScriptPercentage = try data.percentage(.scriptScript)
        self.identity = identity; self.closure = closure; self.data = data; self.glyphs = glyphs; self.ownerIdentity = ownerIdentity
        constructionInventory = inventory; self.physicalGlyphs = physicalGlyphs
        physicalAccentRoles = accentRoles
        self.decorationRoles = decorationRoles
        commonInventory = common
        everydayInventory = everyday
        structuralInventory = structural
        commonConstructions = Dictionary(uniqueKeysWithValues:(common?.verticalConstructions ?? everyday?.verticalConstructions ?? structural?.verticalConstructions ?? []).map { ($0.key.baseGlyph,$0) })
        var horizontal = Dictionary(uniqueKeysWithValues:(structural?.horizontalConstructions ?? []).map { ($0.key.baseGlyph,$0) })
        if let decorationRoles {
            for construction in decorationRoles.constructions.values { horizontal[construction.key.baseGlyph] = construction }
        }
        horizontalConstructions = horizontal
    }

    public func glyph(for scalar: UInt32) throws -> OpenTypeGlyphMeasurement {
        if profile == .openTypeW25 || profile == .openTypeW25V2 || profile == .openTypeW25V3 || profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) {
            let selected = (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) ? OpenTypeW26DotlessContract.logicalScalars
                : profile == .openTypeW25V4 ? OpenTypeW26DecorationContract.logicalScalars
                : profile == .openTypeW25V3 ? OpenTypeW26AccentContract.logicalScalars
                : profile == .openTypeW25V2 ? OpenTypeW26Contract.logicalScalars : OpenTypeW25Contract.logicalScalars
            guard selected.contains(scalar) else {
                throw OpenTypeDecodeFailure.unsupported("Scalar outside exact W25 logical source envelope")
            }
            guard let glyph = glyphs[scalar] else {
                throw OpenTypeDecodeFailure.missing("Selected W25 logical scalar absent from the pinned font")
            }
            return glyph
        }
        if (profile == .openTypeW24 || profile == .openTypeMacroSymbolsV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroStructuresV1 || (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1)))) {
            guard OpenTypeW24Contract.logicalScalars.contains(scalar) else {
                throw OpenTypeDecodeFailure.unsupported("Scalar outside exact W24 logical source envelope")
            }
            guard let glyph = glyphs[scalar] else {
                throw OpenTypeDecodeFailure.missing("Selected W24 logical scalar absent from the pinned font")
            }
            return glyph
        }
        if profile == .openTypeW23 {
            guard OpenTypeW23Contract.logicalScalars.contains(scalar) else {
                throw OpenTypeDecodeFailure.unsupported("Scalar outside exact W23 logical source envelope")
            }
            guard let glyph = glyphs[scalar] else {
                throw OpenTypeDecodeFailure.missing("Selected W23 logical scalar absent from the pinned font")
            }
            return glyph
        }
        guard let glyph = glyphs[scalar] else { throw OpenTypeDecodeFailure.unsupported("Scalar outside prepared O1 semantic set") }
        return glyph
    }

    public var preparedPhysicalGlyphs: [GlyphID] {
        (constructionInventory == nil && commonInventory == nil && everydayInventory == nil && structuralInventory == nil ? Set(glyphs.values.map(\.glyph)) : Set(physicalGlyphs.keys))
            .sorted { $0.rawValue < $1.rawValue }
    }

    public func construction(for logicalScalar: UInt32) throws -> OpenTypeGlyphConstruction {
        if profile == .openTypeW23 || (profile == .openTypeW24 || profile == .openTypeMacroSymbolsV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroStructuresV1 || (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1)))) || profile == .openTypeW25 || profile == .openTypeW25V2 || profile == .openTypeW25V3 || profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) {
            // Automatic fence routing is separate from ordinary cmap meaning.
            if let c = commonInventory?.inheritedAutomaticDelimiters.constructions[logicalScalar] { return c }
            if let c = everydayInventory?.inheritedAutomaticDelimiters.constructions[logicalScalar] { return c }
            if let c = structuralInventory?.inheritedAutomaticDelimiters.constructions[logicalScalar] { return c }
            return try verticalConstruction(for:logicalScalar)
        }
        guard profile == .openTypeO3, let c = constructionInventory?.constructions[logicalScalar] else {
            throw OpenTypeDecodeFailure.unsupported("Delimiter outside exact prepared O3 semantic closure")
        }
        return c
    }

    public func glyph(_ glyph: GlyphID, in construction: OpenTypeConstructionKey) throws -> OpenTypeGlyphMeasurement {
        if profile == .openTypeW23 || (profile == .openTypeW24 || profile == .openTypeMacroSymbolsV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroStructuresV1 || (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1)))) || profile == .openTypeW25 || profile == .openTypeW25V2 || profile == .openTypeW25V3 || profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) {
            let candidates = construction.direction == .horizontal ? horizontalConstructions : commonConstructions
            guard let c = candidates[construction.baseGlyph], c.key == construction,
                  glyph == c.key.baseGlyph || c.variants.contains(where:{ $0.glyph == glyph })
                    || c.assembly?.parts.contains(where:{ $0.glyph == glyph }) == true,
                  let value = physicalGlyphs[glyph] else {
                throw OpenTypeDecodeFailure.unsupported("Glyph outside exact prepared W23 construction")
            }
            return value
        }
        guard profile == .openTypeO3, constructionInventory?.contains(glyph, in: construction) == true,
              let value = physicalGlyphs[glyph] else {
            throw OpenTypeDecodeFailure.unsupported("Glyph outside exact prepared O3 construction")
        }
        return value
    }

    /// Direct logical cmap construction for radicals/operators. This deliberately
    /// does not apply the inherited automatic-bar delimiter routing.
    public func verticalConstruction(for scalar: UInt32) throws -> OpenTypeGlyphConstruction {
        guard profile == .openTypeW23 || (profile == .openTypeW24 || profile == .openTypeMacroSymbolsV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroStructuresV1 || (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1)))) || profile == .openTypeW25 || profile == .openTypeW25V2 || profile == .openTypeW25V3 || profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) else {
            throw OpenTypeDecodeFailure.unsupported("Direct vertical construction requires W23")
        }
        let glyph = try glyph(for:scalar).glyph
        guard let construction = commonConstructions[glyph] else {
            throw OpenTypeDecodeFailure.missing("No selected W23 vertical MATH construction")
        }
        return construction
    }

    /// Only the actual E-selected accent meanings may use horizontal closure.
    public func horizontalConstruction(for scalar: UInt32) throws -> OpenTypeGlyphConstruction {
        guard profile == .openTypeW25 || profile == .openTypeW25V2 || profile == .openTypeW25V3 || profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))), OpenTypeW25Contract.accentScalars.contains(scalar) else {
            throw OpenTypeDecodeFailure.unsupported("Horizontal construction outside exact W25 accent selection")
        }
        let glyph = try glyph(for:scalar).glyph
        guard let construction = horizontalConstructions[glyph] else {
            throw OpenTypeDecodeFailure.missing("Selected accent has no horizontal MATH construction")
        }
        return construction
    }

    /// Typed role lookup only within the exact prepared v3 physical closure.
    /// Nil is the selected uncovered-glyph policy, not an inherited metric.
    public func physicalSubstitution(for glyph: GlyphID, role: OpenTypeW26AccentContract.PhysicalRole) throws -> OpenTypeGlyphMeasurement? {
        if identity.isCustom && physicalAccentRoles == nil {
            throw OpenTypeDecodeFailure.unsupported("Custom font GSUB accent substitutions are unavailable")
        }
        guard profile == .openTypeW25V3 || profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))), let roles = physicalAccentRoles else {
            throw ContractError.invalid("Physical accent substitution requires exact v3 preparation")
        }
        guard let substitute = roles.substitute(for:glyph,role:role) else { return nil }
        guard let measurement = physicalGlyphs[substitute] else {
            throw ContractError.invalid("Missing actual prepared accent substitute")
        }
        return measurement
    }

    /// Finite physical role authority, independent of atom logical-scalar lookup.
    public func decorationConstruction(for kind: DecorationKind) throws -> OpenTypeGlyphConstruction {
        guard profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))), let construction = decorationRoles?.constructions[kind] else {
            throw OpenTypeDecodeFailure.unsupported("Decoration outside exact prepared v4 physical roles")
        }
        return construction
    }

    /// Every level uses the same nominal text size. Deep scripts never multiply
    /// script percentages recursively (STIX70/55, independent of compatibility).
    public func size(for style: MathStyle, nominal: DrawingPoints) throws -> DrawingPoints {
        let result: DrawingPoints
        switch style {
        case .display, .text: result = nominal
        case .script: result = try scriptPercentage.applying(toNominal: nominal)
        case .scriptScript: result = try scriptScriptPercentage.applying(toNominal: nominal)
        }
        guard nominal.value > 0, nominal.value <= 4096, result.value > 0, result.value <= 4096 else {
            throw ContractError.limitExceeded("Unrepresentable OpenType style size")
        }
        return result
    }
}
