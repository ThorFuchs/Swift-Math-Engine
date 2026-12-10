import Foundation
import SwiftMathDigest
import RhoeMathModel

/// Only exact E-hashed physical role bytes plus actual decoded GSUB/MATH can
/// create this selection. No caller-provided glyph map or decoded initializer.
public struct OpenTypeAccentRoleInventory: Sendable {
    public let physicalGlyphs: [GlyphID]
    public let gsub: OpenTypeGSUBAccentInventory
    private let mappings: [OpenTypeW26AccentContract.PhysicalRole: [GlyphID: GlyphID]]

    private struct Value: Decodable { let value, deviceOffset: Int }
    private struct Physical: Decodable {
        let glyphID, advance, leftSideBearing: Int
        let italicCorrection, topAccentAttachment: Value?
        let extendedShape: Bool
    }
    private struct Role: Decodable {
        let role: OpenTypeW26AccentContract.PhysicalRole
        let tag: String
        let featureIndex, lookupIndex: Int
        let required: Bool
        let pairs: [[Int]]
    }
    private struct Policy: Decodable {
        let revision, comparison: String
        let thresholdFontDesignUnits: Double
    }
    private struct Document: Decodable {
        let revision: String
        let fontSHA256: String
        let physicalClosureCount: Int
        let physicalClosure: [Physical]
        let roles: [Role]
        let baseHeightPolicy: Policy
    }

    package init(data: OpenTypeFontData, gsubTable: [UInt8], rolesData: Data) throws {
        guard rolesData.count <= 2*1024*1024,
              Digest.hex(Digest.sha256(rolesData)) == OpenTypeW26AccentContract.physicalRolesSHA256 else {
            throw ContractError.invalid("Changed/missing exact E accent role resource")
        }
        let document = try JSONDecoder().decode(Document.self,from:rolesData)
        let decoded = try OpenTypeGSUBAccentInventory(data:data,table:gsubTable)
        guard document.revision == OpenTypeW26AccentContract.physicalRolesRevision,
              document.fontSHA256 == data.resource.binarySHA256.hex,
              document.roles.count == 2, decoded.lookups.count == 2,
              document.physicalClosureCount == OpenTypeW26AccentContract.physicalClosureCount,
              document.physicalClosure.count == document.physicalClosureCount,
              decoded.gsubSHA256.hex == OpenTypeW26AccentContract.gsubSHA256,
              document.baseHeightPolicy.revision == OpenTypeW26AccentContract.baseHeightPolicy,
              document.baseHeightPolicy.comparison == "strictGreaterThan",
              document.baseHeightPolicy.thresholdFontDesignUnits == OpenTypeW26AccentContract.flattenedAccentBaseHeight,
              (try data.length(.flattenedAccentBaseHeight)).value == document.baseHeightPolicy.thresholdFontDesignUnits else {
            throw ContractError.invalid("E accent role/GSUB/MATH policy mismatch")
        }
        var mapping: [OpenTypeW26AccentContract.PhysicalRole: [GlyphID: GlyphID]] = [:]
        var expected = Set<GlyphID>()
        for selected in document.roles {
            let tag = selected.role == .aboveAccentDotlessBase ? "dtls":"flac"
            guard mapping[selected.role] == nil, selected.tag == tag,
                  let raw = decoded.lookups.first(where:{ $0.feature.rawValue == tag }),
                  selected.featureIndex == raw.featureIndex, selected.lookupIndex == raw.lookupIndex,
                  selected.required == raw.requiredInMathDefault,
                  selected.pairs.count == raw.pairs.count else {
                throw ContractError.invalid("Accent role route/order mismatch")
            }
            var pairs: [GlyphID: GlyphID] = [:]
            for (original, declared) in zip(raw.pairs,selected.pairs) {
                guard declared == [Int(original.source.id.rawValue),Int(original.substitute.id.rawValue)] else {
                    throw ContractError.invalid("Accent role differs from actual GSUB pair")
                }
                pairs[original.source.id] = original.substitute.id
                expected.insert(original.source.id); expected.insert(original.substitute.id)
            }
            mapping[selected.role] = pairs
        }
        // Construction closure is computed from actual font records, never
        // trusted from resource IDs alone or expanded by arbitrary cmap union.
        for glyph in Array(expected) {
            for direction in [OpenTypeConstructionDirection.horizontal,.vertical] {
                if let construction = try data.construction(of:glyph,direction:direction) {
                    expected.formUnion(construction.variants.map(\.glyph))
                    expected.formUnion(construction.assembly?.parts.map(\.glyph) ?? [])
                }
            }
        }
        var physical = Set<GlyphID>()
        for record in document.physicalClosure {
            guard record.glyphID > 0, record.glyphID < Int(data.resource.glyphCount) else {
                throw ContractError.invalid("Accent role physical glyph bound")
            }
            let id = GlyphID(rawValue:UInt16(record.glyphID))
            guard physical.insert(id).inserted, expected.contains(id),
                  record.advance == Int(try data.advance(of:id).value),
                  record.leftSideBearing == Int(try data.leftSideBearing(of:id).value),
                  record.italicCorrection?.value == (try data.italicCorrection(of:id)).map({ Int($0.value) }),
                  record.topAccentAttachment?.value == (try data.topAccentAttachment(of:id)).map({ Int($0.value) }),
                  record.extendedShape == (try data.isExtendedShape(id)),
                  (record.italicCorrection?.deviceOffset ?? 0) == 0, (record.topAccentAttachment?.deviceOffset ?? 0) == 0 else {
                throw ContractError.invalid("Accent role actual raw metrics/closure mismatch")
            }
        }
        guard physical == expected, physical.count == OpenTypeW26AccentContract.physicalClosureCount else {
            throw ContractError.invalid("Incomplete exact accent physical closure")
        }
        physicalGlyphs = physical.sorted { $0.rawValue < $1.rawValue }; mappings = mapping; gsub = decoded
    }

    /// Derive the custom face's active math GSUB substitutions and physical closure.
    package init(customData data: OpenTypeFontData, gsubTable: [UInt8]) throws {
        let decoded = try OpenTypeGSUBAccentInventory(data: data, table: gsubTable, custom: true)
        var selected: [OpenTypeW26AccentContract.PhysicalRole: [GlyphID: GlyphID]] = [:]
        var physical = Set<GlyphID>()
        for lookup in decoded.lookups {
            let role: OpenTypeW26AccentContract.PhysicalRole = lookup.feature == .dtls ? .aboveAccentDotlessBase : .flattenedAboveAccentChosenMark
            var mapping = selected[role] ?? [:]
            let pairs = Dictionary(uniqueKeysWithValues: lookup.pairs.map { ($0.source.id, $0.substitute.id) })
            let sources = Set(mapping.keys).union(pairs.keys)
            guard sources.count <= OpenTypeW23FontInventory.maximumPhysicalGlyphs else { throw OpenTypeDecodeFailure.budget("custom GSUB mappings") }
            for source in sources {
                let current = mapping[source] ?? source
                let next = pairs[current] ?? current
                if next == source { mapping.removeValue(forKey: source) } else { mapping[source] = next }
            }
            selected[role] = mapping
            for pair in lookup.pairs { physical.insert(pair.source.id); physical.insert(pair.substitute.id) }
        }
        for glyph in Array(physical) {
            for direction in [OpenTypeConstructionDirection.horizontal, .vertical] {
                if let construction = try data.construction(of: glyph, direction: direction) {
                    physical.formUnion(construction.variants.map(\.glyph))
                    physical.formUnion(construction.assembly?.parts.map(\.glyph) ?? [])
                }
            }
        }
        guard physical.count <= OpenTypeW23FontInventory.maximumPhysicalGlyphs else { throw OpenTypeDecodeFailure.budget("custom GSUB physical closure") }
        physicalGlyphs = physical.sorted { $0.rawValue < $1.rawValue }; mappings = selected; gsub = decoded
    }

    package func substitute(for glyph: GlyphID, role: OpenTypeW26AccentContract.PhysicalRole) -> GlyphID? {
        mappings[role]?[glyph]
    }
}
