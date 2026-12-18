import Foundation
import SwiftMathModel

/// Immutable native observations plus byte-derived MATH. Public construction from
/// decoded tables/JSON is intentionally unavailable; the Apple owner creates it.
package struct PreparedOpenTypeMetrics: Sendable {
    package static let revision = OpenTypeMathContract.metricsRevision
    package let metricsRevision: String
    package let layoutPolicy: String
    package let profile: LayoutProfile
    package let ownerIdentity: UUID
    package let identity: OpenTypeMathResourceIdentity
    package let closure: FontClosure
    package let data: OpenTypeFontData
    package let scriptPercentage, scriptScriptPercentage: MathPercentage
    private let glyphs: [UInt32: OpenTypeGlyphMeasurement]
    /// The accents of `OpenTypeLatestAccents` that this font maps, measured.
    private let latestAccents: [UInt32: OpenTypeGlyphMeasurement]
    package let structuralInventory: OpenTypeStructuralFontInventory?
    package let physicalAccentRoles: OpenTypeAccentRoleInventory?
    package let decorationRoles: OpenTypeDecorationRoleInventory?
    private let physicalGlyphs: [GlyphID: OpenTypeGlyphMeasurement]
    /// The script-style (`ssty`) alternates of the primes' glyphs, measured.
    private let scriptPrimes: [GlyphID: [OpenTypeGlyphMeasurement]]
    private let commonConstructions: [GlyphID: OpenTypeGlyphConstruction]
    private let horizontalConstructions: [GlyphID: OpenTypeGlyphConstruction]

    package init(identity: OpenTypeMathResourceIdentity, closure: FontClosure, data: OpenTypeFontData, ownerIdentity: UUID,
                 glyphs: [UInt32: OpenTypeGlyphMeasurement], profile: LayoutProfile,
                 physicalGlyphs: [GlyphID: OpenTypeGlyphMeasurement] = [:], accentRoles: OpenTypeAccentRoleInventory? = nil,
                 decorationRoles: OpenTypeDecorationRoleInventory? = nil,
                 latestAccents: [UInt32: OpenTypeGlyphMeasurement] = [:],
                 scriptPrimes: [GlyphID: [OpenTypeGlyphMeasurement]] = [:]) throws {
        metricsRevision = try OpenTypeMathContract.metricsRevision(for:profile)
        layoutPolicy = try OpenTypeMathContract.layoutPolicy(for:profile)
        self.profile = profile
        let selected = try OpenTypeMathResourceIdentity.selected(for: profile, face: identity.face)
        // The one structural envelope.
        let structural = try OpenTypeStructuralFontInventory(data:data,profile:profile)
        let selectedScalars = structural.scalars
        let expectedScalars = Set(selectedScalars.filter { $0.glyph != nil }.map(\.logicalScalar))
        guard identity == selected, closure.resolution == .openTypeMath(identity),
              closure.fonts == [identity.font], closure.stage == .observed,
              data.resource == identity.font, data.mathSHA256 == identity.mathSHA256,
              data.decoderRevision == identity.decoderRevision,
              data.rawDecoderRevision == OpenTypeMathDecoder.revision,
              data.rawMath.decoderRevision == data.rawDecoderRevision,
              data.rawMath.devicePolicy == "decodedRawUnappliedDesignUnits",
              data.devicePolicy == identity.devicePolicy,
              Set(glyphs.keys) == expectedScalars,
              accentRoles != nil, decorationRoles != nil else {
            throw ContractError.invalid("OpenType prepared snapshot identity/closure/coverage mismatch")
        }
        for (scalar, measurement) in glyphs {
            guard measurement.glyph == (try data.glyph(for: scalar)),
                  measurement.advance == (try data.advance(of: measurement.glyph)) else {
                throw ContractError.invalid("OpenType prepared glyph/data identity mismatch")
            }
        }
        do {
            let expectedPhysical = structural.physicalGlyphs
            guard latestAccents.keys.allSatisfy(OpenTypeLatestAccents.scalars.contains) else {
                throw ContractError.invalid("Latest accents outside their finite set")
            }
            for (scalar, measurement) in latestAccents {
                guard measurement.glyph == (try data.glyph(for: scalar)), let physical = physicalGlyphs[measurement.glyph],
                      physical.advance == measurement.advance, physical.inkX == measurement.inkX, physical.inkY == measurement.inkY,
                      physical.inkWidth == measurement.inkWidth, physical.inkHeight == measurement.inkHeight else {
                    throw ContractError.invalid("Latest accent glyph/data identity mismatch")
                }
            }
            let latest = latestAccents.values.map(\.glyph)
            let primes = scriptPrimes.values.flatMap { $0.map(\.glyph) }
            for (base, alternates) in scriptPrimes {
                guard !alternates.isEmpty, OpenTypeScriptPrimes.scalars.contains(where: { (try? data.glyph(for: $0)) == base }) else {
                    throw ContractError.invalid("Script prime outside its finite set")
                }
            }
            guard Set(physicalGlyphs.keys) == Set(expectedPhysical+(accentRoles?.physicalGlyphs ?? [])+(decorationRoles?.physicalGlyphs ?? [])+latest+primes) else {
                throw ContractError.invalid("Physical closure mismatch")
            }
            for (id, measurement) in physicalGlyphs {
                guard measurement.glyph == id, measurement.advance == (try data.advance(of:id)) else {
                    throw ContractError.invalid("Physical measurement identity mismatch")
                }
            }
            for measurement in glyphs.values {
                guard let physical = physicalGlyphs[measurement.glyph],
                      physical.advance == measurement.advance, physical.inkX == measurement.inkX,
                      physical.inkY == measurement.inkY, physical.inkWidth == measurement.inkWidth,
                      physical.inkHeight == measurement.inkHeight else {
                    throw ContractError.invalid("Semantic/physical observation mismatch")
                }
            }
        }
        scriptPercentage = try data.percentage(.script)
        scriptScriptPercentage = try data.percentage(.scriptScript)
        self.identity = identity; self.closure = closure; self.data = data; self.glyphs = glyphs; self.ownerIdentity = ownerIdentity
        self.latestAccents = latestAccents
        self.scriptPrimes = scriptPrimes
        self.physicalGlyphs = physicalGlyphs
        physicalAccentRoles = accentRoles
        self.decorationRoles = decorationRoles
        structuralInventory = structural
        commonConstructions = Dictionary(uniqueKeysWithValues:structural.verticalConstructions.map { ($0.key.baseGlyph,$0) })
        var horizontal = Dictionary(uniqueKeysWithValues:structural.horizontalConstructions.map { ($0.key.baseGlyph,$0) })
        if let decorationRoles {
            for construction in decorationRoles.constructions.values { horizontal[construction.key.baseGlyph] = construction }
        }
        horizontalConstructions = horizontal
    }

    package func glyph(for scalar: UInt32) throws -> OpenTypeGlyphMeasurement {
        if OpenTypeLatestAccents.scalars.contains(scalar) {
            guard let glyph = latestAccents[scalar] else {
                throw OpenTypeDecodeFailure.missing("Latest accent absent from the pinned font")
            }
            return glyph
        }
        let selected = OpenTypeDotlessContract.logicalScalars
        guard selected.contains(scalar) else {
            throw OpenTypeDecodeFailure.unsupported("Scalar outside the exact logical source envelope")
        }
        guard let glyph = glyphs[scalar] else {
            throw OpenTypeDecodeFailure.missing("Selected logical scalar absent from the pinned font")
        }
        return glyph
    }

    /// The glyph that draws `glyph`, a prime's, in `style`: its script-style
    /// variant in script and scriptscript style where the font has one.
    package func scriptPrime(for glyph: OpenTypeGlyphMeasurement, style: MathStyle) -> OpenTypeGlyphMeasurement? {
        guard style == .script || style == .scriptScript, let alternates = scriptPrimes[glyph.glyph] else { return nil }
        return style == .scriptScript && alternates.count > 1 ? alternates[1] : alternates[0]
    }

    package var preparedPhysicalGlyphs: [GlyphID] {
        Set(physicalGlyphs.keys).sorted { $0.rawValue < $1.rawValue }
    }

    package func construction(for logicalScalar: UInt32) throws -> OpenTypeGlyphConstruction {
        // Automatic fence routing is separate from ordinary cmap meaning.
        if let c = structuralInventory?.inheritedAutomaticDelimiters.constructions[logicalScalar] { return c }
        return try verticalConstruction(for:logicalScalar)
    }

    package func glyph(_ glyph: GlyphID, in construction: OpenTypeConstructionKey) throws -> OpenTypeGlyphMeasurement {
        let candidates = construction.direction == .horizontal ? horizontalConstructions : commonConstructions
        guard let c = candidates[construction.baseGlyph], c.key == construction,
              glyph == c.key.baseGlyph || c.variants.contains(where:{ $0.glyph == glyph })
                || c.assembly?.parts.contains(where:{ $0.glyph == glyph }) == true,
              let value = physicalGlyphs[glyph] else {
            throw OpenTypeDecodeFailure.unsupported("Glyph outside the exact prepared construction")
        }
        return value
    }

    /// Direct logical cmap construction for radicals/operators. This deliberately
    /// does not apply the inherited automatic-bar delimiter routing.
    package func verticalConstruction(for scalar: UInt32) throws -> OpenTypeGlyphConstruction {
        let glyph = try glyph(for:scalar).glyph
        guard let construction = commonConstructions[glyph] else {
            throw OpenTypeDecodeFailure.missing("No selected vertical MATH construction")
        }
        return construction
    }

    /// Only the actual E-selected accent meanings may use horizontal closure.
    package func horizontalConstruction(for scalar: UInt32) throws -> OpenTypeGlyphConstruction {
        guard OpenTypeStructuralContract.accentScalars.contains(scalar) else {
            throw OpenTypeDecodeFailure.unsupported("Horizontal construction outside accent selection")
        }
        let glyph = try glyph(for:scalar).glyph
        guard let construction = horizontalConstructions[glyph] else {
            throw OpenTypeDecodeFailure.missing("Selected accent has no horizontal MATH construction")
        }
        return construction
    }

    /// Typed role lookup only within the exact prepared v3 physical closure.
    /// Nil is the selected uncovered-glyph policy, not an inherited metric.
    package func physicalSubstitution(for glyph: GlyphID, role: OpenTypeAccentContract.PhysicalRole) throws -> OpenTypeGlyphMeasurement? {
        guard let roles = physicalAccentRoles else {
            throw ContractError.invalid("Physical accent substitution requires exact v3 preparation")
        }
        guard let substitute = roles.substitute(for:glyph,role:role) else { return nil }
        guard let measurement = physicalGlyphs[substitute] else {
            throw ContractError.invalid("Missing actual prepared accent substitute")
        }
        return measurement
    }

    /// Finite physical role authority, independent of atom logical-scalar lookup.
    package func decorationConstruction(for kind: DecorationKind) throws -> OpenTypeGlyphConstruction {
        guard let construction = decorationRoles?.constructions[kind] else {
            throw OpenTypeDecodeFailure.unsupported("Decoration outside exact prepared v4 physical roles")
        }
        return construction
    }

    /// Every level uses the same nominal text size. Deep scripts never multiply
    /// script percentages recursively (STIX70/55, independent of compatibility).
    /// The point size of `style` at a KaTeX text size: the text size scales the
    /// nominal size, and the MATH table's script percentages apply from there.
    package func size(for style: MathStyle, at textSize: MathSize, nominal: DrawingPoints) throws -> DrawingPoints {
        try size(for: style, nominal: textSize == .normalsize ? nominal : DrawingPoints(nominal.value * textSize.multiplier))
    }

    /// Every point size a layout at `nominal` may request.
    package func sizeEnvelope(nominal: DrawingPoints) throws -> [DrawingPoints] {
        try MathSize.allCases.flatMap { textSize in
            try [MathStyle.text, .script, .scriptScript].map { try size(for: $0, at: textSize, nominal: nominal) }
        }
    }

    package func size(for style: MathStyle, nominal: DrawingPoints) throws -> DrawingPoints {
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
