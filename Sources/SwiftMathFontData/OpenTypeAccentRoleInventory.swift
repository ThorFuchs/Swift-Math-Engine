import Foundation
import SwiftMathDigest
import SwiftMathModel

/// Only exact E-hashed physical role bytes plus actual decoded GSUB/MATH can
/// create this selection. No caller-provided glyph map or decoded initializer.
package struct OpenTypeAccentRoleInventory: Sendable {
    package let physicalGlyphs: [GlyphID]
    package let gsub: OpenTypeGSUBAccentInventory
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
        let key = FontDerivedKey("w26-accent-roles", data, String(gsubTable.count), extra: Data(gsubTable) + rolesData)
        self = try FontDerivedCache.shared.value(key) {
            try Self(uncached: data, gsubTable: gsubTable, rolesData: rolesData)
        }
    }

    private init(uncached data: OpenTypeFontData, gsubTable: [UInt8], rolesData: Data) throws {
        guard let face = OpenTypeMathFace.of(data.resource) else {
            throw ContractError.invalid("Changed/missing exact E accent role resource")
        }
        let contract = face.accentRoles
        guard rolesData.count <= 2*1024*1024,
              Digest.hex(Digest.sha256(rolesData)) == contract.sha256 else {
            throw ContractError.invalid("Changed/missing exact E accent role resource")
        }
        let document = try JSONDecoder().decode(Document.self,from:rolesData)
        let decoded = try OpenTypeGSUBAccentInventory(data:data,table:gsubTable)
        guard document.revision == contract.revision,
              document.fontSHA256 == data.resource.binarySHA256.hex,
              document.roles.count == contract.features.count, decoded.lookups.count == contract.features.count,
              document.physicalClosureCount == contract.physicalClosureCount,
              document.physicalClosure.count == document.physicalClosureCount,
              decoded.gsubSHA256.hex == contract.gsubSHA256,
              document.baseHeightPolicy.revision == OpenTypeW26AccentContract.baseHeightPolicy,
              document.baseHeightPolicy.comparison == "strictGreaterThan",
              document.baseHeightPolicy.thresholdFontDesignUnits == contract.flattenedAccentBaseHeight,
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
        guard physical == expected, physical.count == contract.physicalClosureCount else {
            throw ContractError.invalid("Incomplete exact accent physical closure")
        }
        physicalGlyphs = physical.sorted { $0.rawValue < $1.rawValue }; mappings = mapping; gsub = decoded
    }

    package func substitute(for glyph: GlyphID, role: OpenTypeW26AccentContract.PhysicalRole) -> GlyphID? {
        mappings[role]?[glyph]
    }
}
