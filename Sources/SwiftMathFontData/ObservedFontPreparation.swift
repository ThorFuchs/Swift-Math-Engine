import Foundation
import SwiftMathModel

/// One font backend's view of a glyph: Core Text on Apple platforms, FreeType
/// elsewhere, recorded measurements in the coverage tools. Advance and ink are
/// in font design units; a scalar the face does not map has glyph 0.
package struct ObservedGlyph: Sendable {
    package let glyph: UInt16
    package let advance: Double
    /// Ink bounds x, y, width, height; nil for a glyph without outline.
    package let ink: (x: Double, y: Double, width: Double, height: Double)?
    package init(glyph: UInt16, advance: Double, ink: (x: Double, y: Double, width: Double, height: Double)?) {
        self.glyph = glyph; self.advance = advance; self.ink = ink
    }
    package static let missing = ObservedGlyph(glyph: 0, advance: 0, ink: nil)
}

/// The KaTeX-font preparation, independent of the font backend. The metrics
/// come from KaTeX's own tables; observations supply only glyph identities and
/// ink, and every advance is checked against the tables.
package enum KaTeXObservedPreparation {
    package typealias Observe = (KaTeXFace, [UInt32]) throws -> [UInt32: ObservedGlyph]

    package static func metrics(context: KaTeXPreparationContext, closure: FontClosure,
                                selection: FontStyleSelection, operatorSelection: OperatorDelimiterSelection,
                                tableSelection: TableSelection?, authoringSelection: AuthoringSelection?,
                                featureSelection: FeatureSelection?, observe: Observe) throws -> PreparedKaTeXMetrics {
        var prepared: [KaTeXFace: [UInt32: PreparedKaTeXGlyph]] = [:]
        for face in KaTeXMetrics.preparationFaces(context: context, selection: selection, operatorSelection: operatorSelection) {
            let unitsPerEm = try unitsPerEm(face, closure)
            let scalars = KaTeXMetrics.preparationScalars(face: face, context: context, selection: selection, operatorSelection: operatorSelection)
            let observed = try observe(face, scalars.filter { $0 <= 0xffff })
            var glyphs: [UInt32: PreparedKaTeXGlyph] = [:]
            for scalar in scalars {
                guard scalar <= 0xffff, let expected = KaTeXMetrics.physicalAdvance(scalar, face: face),
                      let observation = observed[scalar] else { throw ContractError.invalid("Unprepared scalar") }
                guard observation.glyph != 0 else { throw ContractError.invalid("Pinned font has missing glyph") }
                guard abs(observation.advance / unitsPerEm - expected) <= 0.000001 else {
                    throw ContractError.invalid("Pinned TeX/native advance mismatch: \(face.rawValue)/\(scalar)")
                }
                let ink = observation.ink ?? (0, 0, 0, 0)
                glyphs[scalar] = try .init(glyph: .init(rawValue: observation.glyph), inkX: ink.x / unitsPerEm,
                    inkY: ink.y / unitsPerEm, inkWidth: ink.width / unitsPerEm, inkHeight: ink.height / unitsPerEm)
            }
            prepared[face] = glyphs
        }
        return try PreparedKaTeXMetrics(closure: closure, glyphs: prepared, context: context, selection: selection,
            operatorSelection: operatorSelection, tableSelection: tableSelection,
            authoringSelection: authoringSelection, featureSelection: featureSelection)
    }

    /// The text faces of the one grammar's text: printable ASCII, the pound sign
    /// and the shared accent and dotless repertoires, each with its measured blank.
    package static func sharedTextSpaces(closure: FontClosure, observe: Observe) throws -> PreparedStyledTextSpaces {
        let candidates: [KaTeXFace] = [.main, .mainBold, .mainItalic, .mainBoldItalic,
                                       .sansSerif, .sansSerifBold, .sansSerifItalic, .typewriter]
        var spaces: [FontID: PreparedTextSpace] = [:]
        var allGlyphs: [FontID: [UInt32: PreparedStyledTextGlyph]] = [:]
        for face in candidates where closure.fonts.contains(where: { $0.id == face.fontID }) {
            let unitsPerEm = try unitsPerEm(face, closure)
            guard let blank = try observe(face, [0x00a0])[0x00a0], blank.glyph != 0 else {
                throw ContractError.invalid("Pinned text face has no NBSP glyph")
            }
            guard blank.advance.isFinite, blank.advance > 0, blank.ink.map({ $0.width == 0 && $0.height == 0 }) ?? true else {
                throw ContractError.invalid("Pinned NBSP is not a positive-advance blank")
            }
            spaces[face.fontID] = try PreparedTextSpace(resources: closure, font: face.fontID,
                glyph: GlyphID(rawValue: blank.glyph), advanceEm: blank.advance / unitsPerEm)
            let scalars = Array(UInt32(33)...UInt32(126)) + [UInt32(0x00a3)]
                + SharedTextUnicodeV9.accentScalars.sorted() + SharedTextUnicodeV11.dotlessScalars.sorted()
                + SharedTextUnicodeV12.addedAccentScalars.sorted() + KaTeXTextSymbols.scalars.sorted()
            let observed = try observe(face, scalars.filter { $0 <= 0xffff })
            var records: [UInt32: PreparedStyledTextGlyph] = [:]
            for scalar in scalars {
                // KaTeX's pinned text-mode lookup uses Main-Italic M when these two
                // Latin glyphs have no direct metrics; the physical glyph and its
                // advance are still checked against the pinned Main-Italic font.
                let physicalAdvance = face == .mainItalic ? SharedTextUnicodeV11.mainItalicPhysicalAdvance(for: scalar) : nil
                let metricScalar: UInt32 = physicalAdvance == nil ? scalar : 77
                guard let raw = KaTeXMetrics.character(metricScalar, face: face),
                      let observation = observed[scalar], observation.glyph != 0, let ink = observation.ink else { continue }
                let advance = observation.advance / unitsPerEm
                guard advance.isFinite, KaTeXTextSymbols.physicalAdvanceScalars.contains(scalar)
                        || abs((physicalAdvance ?? raw.advance) - advance) <= (physicalAdvance == nil ? 0.0011 : 0.000001) else { continue }
                records[scalar] = try .init(font: face.fontID, scalar: scalar, glyph: .init(rawValue: observation.glyph),
                    advanceEm: advance, inkX: ink.x / unitsPerEm, inkY: ink.y / unitsPerEm,
                    inkWidth: ink.width / unitsPerEm, inkHeight: ink.height / unitsPerEm,
                    sharedV9Accent: true, sharedV11Dotless: true, sharedV12Accents: true, compatibilityMetricScalar: metricScalar)
            }
            allGlyphs[face.fontID] = records
        }
        return try .init(resources: closure, spaces: spaces, glyphs: allGlyphs, unicodeSelection: true,
                         sharedV9Accents: true, sharedV11Dotless: true, sharedV12Accents: true)
    }

    private static func unitsPerEm(_ face: KaTeXFace, _ closure: FontClosure) throws -> Double {
        guard let resource = closure.fonts.first(where: { $0.id == face.fontID }), resource.unitsPerEm > 0 else {
            throw ContractError.invalid("KaTeX face is not in the prepared closure: " + face.rawValue)
        }
        return Double(resource.unitsPerEm)
    }
}

/// The OpenType math-face preparation, independent of the font backend. The
/// MATH table and advances come from the font bytes; observations supply ink.
package enum OpenTypeObservedPreparation {
    package typealias Measure = ([GlyphID]) throws -> [OpenTypeGlyphMeasurement]

    package static func metrics(data: OpenTypeFontData, bytes: Data, identity: OpenTypeMathResourceIdentity,
                                profile: LayoutProfile, ownerIdentity: UUID, physicalRoleData: Data?,
                                decorationRoleData: Data?, measure: Measure) throws -> PreparedOpenTypeMetrics {
        guard let physicalRoleData, let decorationRoleData else {
            throw ContractError.invalid("Unadmitted OpenType resource/batch")
        }
        let gsub = try OpenTypeSFNT(bytes: Array(bytes)).table("GSUB")
        let accentRoles = try OpenTypeAccentRoleInventory(data: data, gsubTable: gsub, rolesData: physicalRoleData)
        let decorationRoles = try OpenTypeDecorationRoleInventory(data: data, rolesData: decorationRoleData)
        let inventory = try OpenTypeStructuralFontInventory(data: data, profile: profile)
        let physicalGlyphs = Set(inventory.physicalGlyphs + accentRoles.physicalGlyphs + decorationRoles.physicalGlyphs)
            .sorted { $0.rawValue < $1.rawValue }
        let scalars = inventory.scalars
        // The accents of the living grammar beyond the frozen envelope, from the font's own cmap.
        var latestGlyphs: [UInt32: GlyphID] = [:]
        for scalar in OpenTypeLatestAccents.scalars { if let glyph = try? data.glyph(for: scalar) { latestGlyphs[scalar] = glyph } }
        // The script-style variants of the primes, from the font's own GSUB.
        var primeGlyphs = Set<GlyphID>()
        for scalar in OpenTypeScriptPrimes.scalars { if let glyph = try? data.glyph(for: scalar) { primeGlyphs.insert(glyph) } }
        let primeAlternates = try OpenTypeScriptStyleVariants.alternates(of: primeGlyphs, gsub: gsub,
                                                                         glyphCount: Int(data.resource.glyphCount))
        let measured = Set(physicalGlyphs + latestGlyphs.values + primeAlternates.values.flatMap { $0 })
            .sorted { $0.rawValue < $1.rawValue }
        let physical = Dictionary(uniqueKeysWithValues: try measure(measured).map { ($0.glyph, $0) })
        let latestAccents = try latestGlyphs.mapValues { glyph -> OpenTypeGlyphMeasurement in
            guard let measurement = physical[glyph] else { throw ContractError.invalid("Missing latest accent observation") }
            return measurement
        }
        let scriptPrimes = try primeAlternates.mapValues { alternates in
            try alternates.map { glyph -> OpenTypeGlyphMeasurement in
                guard let measurement = physical[glyph] else { throw ContractError.invalid("Missing script prime observation") }
                return measurement
            }
        }
        var glyphs: [UInt32: OpenTypeGlyphMeasurement] = [:]
        for record in scalars {
            if let id = record.glyph {
                guard let measurement = physical[id] else { throw ContractError.invalid("Missing batch observation") }
                glyphs[record.logicalScalar] = measurement
            }
        }
        let closure = try FontClosure(resolution: .openTypeMath(identity), fonts: [identity.font], stage: .observed)
        return try .init(identity: identity, closure: closure, data: data, ownerIdentity: ownerIdentity, glyphs: glyphs,
                         profile: profile, physicalGlyphs: physical, accentRoles: accentRoles, decorationRoles: decorationRoles,
                         latestAccents: latestAccents, scriptPrimes: scriptPrimes)
    }
}
