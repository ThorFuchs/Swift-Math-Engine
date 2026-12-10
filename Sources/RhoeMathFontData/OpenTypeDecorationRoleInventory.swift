import Foundation
import SwiftMathDigest
import RhoeMathModel

/// Authenticated finite physical construction roles, separate from atom cmap
/// authority. Original bad joints remain raw data until a request is planned.
public struct OpenTypeDecorationRoleInventory: Sendable {
    public let constructions: [DecorationKind: OpenTypeGlyphConstruction]
    public let physicalGlyphs: [GlyphID]
    private struct Value: Decodable { let value, deviceOffset: Int }
    private struct Physical: Decodable {
        let glyph, advance, leftSideBearing: Int
        let italicCorrection, topAccentAttachment: Value?
    }
    private struct Variant: Decodable { let glyph, advance: Int }
    private struct Part: Decodable { let glyph, startConnector, endConnector, fullAdvance, flags: Int }
    private struct Assembly: Decodable { let italicCorrection, deviceOffset: Int; let parts: [Part] }
    private struct Construction: Decodable { let variants: [Variant]; let assembly: Assembly? }
    private struct Role: Decodable {
        let command: DecorationKind
        let logicalScalar: UInt32
        let glyph: Int
        let horizontalConstruction: Construction
        let rawPhysicalGlyphs: [Int]
    }
    private struct Document: Decodable {
        let revision, fontSHA256: String
        let minimumConnectorOverlap, physicalGlyphCount: Int
        let physicalGlyphs: [Physical]
        let roles: [Role]
    }

    /// Select only actual horizontal constructions in the supplied face.
    package init(customData data: OpenTypeFontData) throws {
        guard data.resource.id.rawValue == "custom-math/sha256/" + data.resource.binarySHA256.hex else {
            throw ContractError.invalid("Custom decoration resource identity")
        }
        var selected: [DecorationKind: OpenTypeGlyphConstruction] = [:], physical = Set<GlyphID>()
        for (kind, scalar) in OpenTypeW26DecorationContract.decorationScalars.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            let glyph: GlyphID
            do { glyph = try data.glyph(for: scalar) }
            catch OpenTypeDecodeFailure.missing { continue }
            guard let construction = try data.construction(of: glyph, direction: .horizontal) else { continue }
            selected[kind] = construction; physical.insert(glyph)
            physical.formUnion(construction.variants.map(\.glyph))
            physical.formUnion(construction.assembly?.parts.map(\.glyph) ?? [])
            guard physical.count <= OpenTypeW23FontInventory.maximumPhysicalGlyphs else { throw OpenTypeDecodeFailure.budget("custom decoration physical closure") }
        }
        constructions = selected; physicalGlyphs = physical.sorted { $0.rawValue < $1.rawValue }
    }

    package init(data: OpenTypeFontData, rolesData: Data) throws {
        guard rolesData.count <= 2*1024*1024,
              Digest.hex(Digest.sha256(rolesData)) == OpenTypeW26DecorationContract.decorationRolesSHA256 else {
            throw ContractError.invalid("Changed/missing exact E decoration role resource")
        }
        let document = try JSONDecoder().decode(Document.self,from:rolesData)
        guard document.revision == OpenTypeW26DecorationContract.decorationRolesRevision,
              document.fontSHA256 == data.resource.binarySHA256.hex,
              data.resource == (try OpenTypeMathContract.stixFont()), data.mathSHA256.hex == OpenTypeMathContract.mathSHA256,
              document.roles.count == OpenTypeW26DecorationContract.decorationScalars.count,
              document.physicalGlyphCount == OpenTypeW26DecorationContract.decorationPhysicalGlyphCount,
              document.physicalGlyphs.count == document.physicalGlyphCount else {
            throw ContractError.invalid("Decoration role font/count/revision mismatch")
        }
        var selected: [DecorationKind: OpenTypeGlyphConstruction] = [:], expected = Set<GlyphID>()
        for role in document.roles {
            guard selected[role.command] == nil, OpenTypeW26DecorationContract.decorationScalars[role.command] == role.logicalScalar,
                  Int(try data.glyph(for:role.logicalScalar).rawValue) == role.glyph else {
                throw ContractError.invalid("Decoration role differs from exact selected meaning/cmap")
            }
            let glyph = GlyphID(rawValue:UInt16(role.glyph))
            guard let actual = try data.construction(of:glyph,direction:.horizontal),
                  actual.minimumConnectorOverlap.value == Double(document.minimumConnectorOverlap),
                  actual.variants.count == role.horizontalConstruction.variants.count else {
                throw ContractError.invalid("Missing/mismatched original decoration construction")
            }
            for (a,b) in zip(actual.variants,role.horizontalConstruction.variants) {
                guard Int(a.glyph.rawValue) == b.glyph, a.advance.value == Double(b.advance) else {
                    throw ContractError.invalid("Decoration variant order/advance mismatch")
                }
            }
            if let a = actual.assembly, let b = role.horizontalConstruction.assembly {
                guard a.parts.count == b.parts.count, a.italicCorrection.value == Double(b.italicCorrection), b.deviceOffset == 0 else {
                    throw ContractError.invalid("Decoration assembly record mismatch")
                }
                for (part,record) in zip(a.parts,b.parts) {
                    guard Int(part.glyph.rawValue) == record.glyph, part.startConnector.value == Double(record.startConnector),
                          part.endConnector.value == Double(record.endConnector), part.fullAdvance.value == Double(record.fullAdvance),
                          record.flags == (part.isExtender ? 1:0) else {
                        throw ContractError.invalid("Decoration original part/connector mismatch")
                    }
                }
            } else if actual.assembly != nil || role.horizontalConstruction.assembly != nil {
                throw ContractError.invalid("Decoration assembly absence mismatch")
            }
            var ids = Set(actual.variants.map(\.glyph)); ids.insert(glyph)
            ids.formUnion(actual.assembly?.parts.map(\.glyph) ?? [])
            guard role.rawPhysicalGlyphs == ids.map({ Int($0.rawValue) }).sorted() else {
                throw ContractError.invalid("Decoration declared physical closure mismatch")
            }
            expected.formUnion(ids); selected[role.command] = actual
        }
        var physical = Set<GlyphID>()
        for record in document.physicalGlyphs {
            guard record.glyph > 0, record.glyph < Int(data.resource.glyphCount) else {
                throw ContractError.invalid("Decoration physical glyph bound")
            }
            let id = GlyphID(rawValue:UInt16(record.glyph))
            guard physical.insert(id).inserted, expected.contains(id),
                  record.advance == Int(try data.advance(of:id).value),
                  record.leftSideBearing == Int(try data.leftSideBearing(of:id).value),
                  record.italicCorrection?.value == (try data.italicCorrection(of:id)).map({ Int($0.value) }),
                  record.topAccentAttachment?.value == (try data.topAccentAttachment(of:id)).map({ Int($0.value) }),
                  (record.italicCorrection?.deviceOffset ?? 0) == 0, (record.topAccentAttachment?.deviceOffset ?? 0) == 0 else {
                throw ContractError.invalid("Decoration actual metrics/physical closure mismatch")
            }
        }
        guard physical == expected, Set(selected.keys) == Set(OpenTypeW26DecorationContract.decorationScalars.keys) else {
            throw ContractError.invalid("Incomplete exact decoration role closure")
        }
        physicalGlyphs = physical.sorted { $0.rawValue < $1.rawValue }; constructions = selected
    }
}
