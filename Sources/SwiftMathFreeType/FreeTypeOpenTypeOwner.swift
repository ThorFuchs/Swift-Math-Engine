import Foundation
import RhoeMathModel
import RhoeMathFontData
import RhoeMathOpenTypeResources

/// Authenticated STIX owner for the existing shared OpenType layout profile.
package final class FreeTypeOpenTypeOwner {
    package let closure: FontClosure
    package let metrics: PreparedOpenTypeMetrics
    package let gate: OpenTypeRequestGate
    private let font: FreeTypeOutlineFont
    private var active = false

    package init(profile: LayoutProfile, custom: CustomOpenTypeMathFont? = nil, bytes supplied: Data? = nil) throws {
        guard profile == .openTypeMacroSharedV15 else { throw ContractError.invalid("Unsupported OpenType profile") }
        let identity = try custom?.identity ?? OpenTypeW26DotlessContract.resources
        let bytes = try supplied ?? OpenTypeMathResources.stixW26DotlessData()
        let decoded = try custom?.data ?? OpenTypeFontData(bytes: Array(bytes), resource: identity.font, mathSHA256: identity.mathSHA256)
        let font = try FreeTypeOutlineFont(bytes: bytes, resource: identity.font)
        let sfnt = try OpenTypeSFNT(bytes: Array(bytes))
        let accents: OpenTypeAccentRoleInventory?
        if custom != nil { accents = try? OpenTypeAccentRoleInventory(customData: decoded, gsubTable: sfnt.table("GSUB")) }
        else { accents = try OpenTypeAccentRoleInventory(data: decoded, gsubTable: sfnt.table("GSUB"), rolesData: OpenTypeMathResources.w26AccentRolesData()) }
        let decorations = try custom != nil ? OpenTypeDecorationRoleInventory(customData: decoded)
            : OpenTypeDecorationRoleInventory(data: decoded, rolesData: OpenTypeMathResources.w26DecorationRolesData())
        let inventory = try OpenTypeW25FontInventory(data: decoded, profile: .openTypeW25V5, custom: custom != nil)
        let glyphs = Set(inventory.physicalGlyphs + (accents?.physicalGlyphs ?? []) + decorations.physicalGlyphs)
        guard !glyphs.isEmpty, glyphs.count <= OpenTypeW23FontInventory.maximumPhysicalGlyphs else {
            throw ContractError.invalid("Invalid OpenType physical glyph inventory")
        }
        var physical: [GlyphID: OpenTypeGlyphMeasurement] = [:]
        for glyph in glyphs {
            let observed = try font.observe(glyph: glyph, pointSize: DrawingPoints(1000))
            let advance = try decoded.advance(of: glyph)
            guard abs(observed.advance - advance.value) <= 0.00001 else {
                throw ContractError.invalid("FreeType/raw OpenType advance disagreement")
            }
            physical[glyph] = try OpenTypeGlyphMeasurement(glyph: glyph, advance: advance,
                inkX: FontDesignUnits(observed.inkX), inkY: FontDesignUnits(observed.inkY),
                inkWidth: FontDesignUnits(observed.inkWidth), inkHeight: FontDesignUnits(observed.inkHeight))
        }
        var logical: [UInt32: OpenTypeGlyphMeasurement] = [:]
        for scalar in inventory.scalars {
            if let glyph = scalar.glyph {
                guard let measurement = physical[glyph] else { throw ContractError.invalid("Missing OpenType glyph measurement") }
                logical[scalar.logicalScalar] = measurement
            }
        }
        let closure = try FontClosure(resolution: .openTypeMath(identity), fonts: [identity.font], stage: .observed)
        let ownerID = UUID()
        self.metrics = try PreparedOpenTypeMetrics(identity: identity, closure: closure, data: decoded,
            ownerIdentity: ownerID, glyphs: logical, profile: profile, physicalGlyphs: physical,
            accentRoles: accents, decorationRoles: decorations)
        self.gate = try OpenTypeRequestGate(closure: closure, ownerIdentity: ownerID, maximumRequests: 1,
                                            profile: profile, assertContext: { try font.checkThread() })
        self.closure = closure
        self.font = font
    }

    package func begin(_ request: LayoutRequest, token: RequestToken) throws {
        guard !active else { throw ContractError.invalid("Reentrant OpenType operation") }
        try gate.begin(token: token, request: request); active = true
    }
    package func outline(resource: FontResource, size: DrawingPoints, glyph: GlyphID) throws -> [PathElement] {
        let request = try gate.activeRequest()
        guard active, closure.fonts == [resource] else { throw ContractError.invalid("OpenType font identity mismatch") }
        let allowed = try [MathStyle.text, .script, .scriptScript].map { try metrics.size(for: $0, nominal: request.nominalSize) }
        guard allowed.contains(size) else { throw ContractError.invalid("OpenType glyph size outside active style envelope") }
        return try font.observe(glyph: glyph, pointSize: size).path
    }
    package func finish() throws { try gate.end(); active = false }
    package func close() throws {
        if active { try gate.invalidate(); active = false }
        try gate.close(); try font.close()
    }
}
