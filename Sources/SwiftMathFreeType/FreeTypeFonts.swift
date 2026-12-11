import Foundation
import SwiftMathModel
import SwiftMathFontData
import SwiftMathCatalog
import SwiftMathDigest
import SwiftMathKaTeXResources
import SwiftMathOpenTypeResources

/// The pinned KaTeX faces read with FreeType. The metrics are KaTeX's own
/// tables; FreeType supplies glyph identities, ink and outlines.
package final class FreeTypeKaTeXFonts {
    private struct Inventory: Decodable {
        let schemaVersion: Int
        let revision, commit, profile: String
        let files: [Entry]
        struct Entry: Decodable { let path: String; let bytes: Int; let sha256: String }
    }
    private static let inventoryHash = "58781d8b4422cc7a63f0abab0f833c67f586aadbd8d9b9d8a15ea98150c416bc"
    package let closure: FontClosure
    package let metrics: PreparedKaTeXMetrics
    private var faces: [FontID: FreeTypeOutlineFont]

    package init(selections: W24OwnerSelections) throws {
        let context = KaTeXPreparationContext.w24EverydaySource
        let operators = selections.operatorDelimiter, selection = operators.fontStyle
        let inventoryData = try Data(contentsOf: KaTeXFontAssets.inventoryURL)
        guard Digest.hex(Digest.sha256(inventoryData)) == Self.inventoryHash else {
            throw ContractError.invalid("KaTeX font inventory hash mismatch")
        }
        let inventory = try JSONDecoder().decode(Inventory.self, from: inventoryData)
        guard inventory.schemaVersion == 1, inventory.revision == KaTeXFontAssets.revision,
              inventory.commit == EngineContract.katexCommit, inventory.profile == LayoutProfile.katex019.rawValue else {
            throw ContractError.invalid("KaTeX font inventory identity mismatch")
        }
        var native: [FontID: FreeTypeOutlineFont] = [:], fonts: [KaTeXFace: FreeTypeOutlineFont] = [:]
        var resources: [FontResource] = []
        do {
            for face in KaTeXMetrics.preparationFaces(context: context, selection: selection, operatorSelection: operators) {
                if face == .stixFallback {
                    let data = try OpenTypeMathResources.stixData()
                    guard Digest.hex(Digest.sha256(data)) == KaTeXFallback.fontSHA256 else {
                        throw ContractError.invalid("KaTeX fallback font hash mismatch")
                    }
                    let resource = try OpenTypeMathContract.stixFont()
                    guard resource.id == face.fontID else { throw ContractError.invalid("KaTeX fallback font identity mismatch") }
                    let font = try FreeTypeOutlineFont(bytes: data, resource: resource)
                    native[face.fontID] = font; fonts[face] = font; resources.append(resource)
                    continue
                }
                guard let entry = inventory.files.first(where: { $0.path == "Fonts/" + face.fileName }),
                      let url = KaTeXFontAssets.fontURL(fileName: face.fileName) else {
                    throw ContractError.invalid("Missing exact KaTeX face: " + face.rawValue)
                }
                let data = try Data(contentsOf: url)
                guard data.count == entry.bytes else { throw ContractError.invalid("KaTeX font binary size mismatch") }
                let sfnt = try SFNTIdentity(bytes: Array(data))
                let resource = try FontResource(id: face.fontID, binarySHA256: SHA256Digest(entry.sha256), faceIndex: 0,
                    postScriptName: "KaTeX_" + face.rawValue, glyphCount: UInt32(sfnt.glyphCount), unitsPerEm: sfnt.unitsPerEm)
                let font = try FreeTypeOutlineFont(bytes: data, resource: resource)
                native[face.fontID] = font; fonts[face] = font; resources.append(resource)
            }
            closure = try FontClosure(resolution: .katexCompatibility(commit: EngineContract.katexCommit,
                inventorySHA256: SHA256Digest(Self.inventoryHash)), fonts: resources, stage: .observed)
            metrics = try KaTeXObservedPreparation.metrics(context: context, closure: closure, selection: selection,
                operatorSelection: operators, tableSelection: selections.table, authoringSelection: selections.authoring,
                featureSelection: selections.feature) { face, scalars in try Self.observe(fonts[face], scalars) }
            faces = native
        } catch {
            for font in native.values { try? font.close() }
            throw error
        }
    }

    /// The prepared text faces of the one grammar's text.
    package func sharedTextSpaces() throws -> PreparedStyledTextSpaces {
        var byFace: [KaTeXFace: FreeTypeOutlineFont] = [:]
        for face in KaTeXFace.allCases { if let font = faces[face.fontID] { byFace[face] = font } }
        return try KaTeXObservedPreparation.sharedTextSpaces(closure: closure) { face, scalars in try Self.observe(byFace[face], scalars) }
    }

    package func outline(_ resource: FontResource, _ size: DrawingPoints, _ glyph: GlyphID) throws -> [PathElement] {
        guard closure.fonts.contains(resource), let font = faces[resource.id] else { throw ContractError.invalid("Font identity mismatch") }
        return try font.observe(glyph: glyph, pointSize: size).path
    }

    package func close() throws {
        var first: (any Error)?
        for font in faces.values { do { try font.close() } catch { if first == nil { first = error } } }
        faces.removeAll()
        if let first { throw first }
    }

    private static func observe(_ font: FreeTypeOutlineFont?, _ scalars: [UInt32]) throws -> [UInt32: ObservedGlyph] {
        guard let font else { throw ContractError.invalid("KaTeX face is not prepared") }
        var result: [UInt32: ObservedGlyph] = [:]
        for scalar in scalars {
            guard let glyph = try? font.glyph(for: scalar) else { result[scalar] = .missing; continue }
            result[scalar] = try observation(font, glyph)
        }
        return result
    }
}

/// Unscaled advance and ink of one glyph, in design units.
private func observation(_ font: FreeTypeOutlineFont, _ glyph: GlyphID) throws -> ObservedGlyph {
    let observed = try font.observe(glyph: glyph, pointSize: DrawingPoints(1000))
    let inkless = observed.path.isEmpty
    return ObservedGlyph(glyph: glyph.rawValue, advance: observed.advance,
                         ink: inkless ? nil : (observed.inkX, observed.inkY, observed.inkWidth, observed.inkHeight))
}

/// One OpenType math face read with FreeType for one layout profile. The MATH
/// table and advances come from the bytes; FreeType supplies ink and outlines.
package final class FreeTypeOpenTypeMath {
    package let metrics: PreparedOpenTypeMetrics
    /// The current request's gate; each request gets a fresh one-request gate.
    package private(set) var gate: OpenTypeRequestGate
    package var closure: FontClosure { metrics.closure }
    private let font: FreeTypeOutlineFont

    package init(face: OpenTypeMathFace, profile: LayoutProfile) throws {
        let structural = profile != .openTypeW24
        let identity: OpenTypeMathResourceIdentity = try structural ? .w26Dotless(face) : .w24(face)
        let bytes = try OpenTypeMathResources.mathData(face, structural ? .dotless : .w24)
        let data = try OpenTypeFontData(bytes: Array(bytes), resource: identity.font, mathSHA256: identity.mathSHA256)
        let font = try FreeTypeOutlineFont(bytes: bytes, resource: identity.font)
        do {
            let owner = UUID()
            metrics = try OpenTypeObservedPreparation.metrics(data: data, bytes: bytes, identity: identity, profile: profile,
                ownerIdentity: owner,
                physicalRoleData: structural ? OpenTypeMathResources.accentRolesData(face) : nil,
                decorationRoleData: structural ? OpenTypeMathResources.decorationRolesData(face) : nil) { glyphs in
                    try glyphs.map { glyph in
                        let observed = try font.observe(glyph: glyph, pointSize: DrawingPoints(Double(identity.font.unitsPerEm)))
                        let advance = try data.advance(of: glyph)
                        guard abs(observed.advance - advance.value) <= 0.00001 else {
                            throw ContractError.invalid("FreeType/raw OpenType advance disagreement")
                        }
                        return try OpenTypeGlyphMeasurement(glyph: glyph, advance: advance,
                            inkX: FontDesignUnits(observed.inkX), inkY: FontDesignUnits(observed.inkY),
                            inkWidth: FontDesignUnits(observed.inkWidth), inkHeight: FontDesignUnits(observed.inkHeight))
                    }
                }
            gate = try OpenTypeRequestGate(closure: metrics.closure, ownerIdentity: owner, maximumRequests: 1,
                                           profile: profile, assertContext: { try font.checkThread() })
            self.font = font
        } catch {
            try? font.close(); throw error
        }
    }

    /// Opens a fresh gate for the next request.
    package func renewGate() throws -> OpenTypeRequestGate {
        let font = self.font
        try? gate.close()
        gate = try OpenTypeRequestGate(closure: metrics.closure, ownerIdentity: metrics.ownerIdentity, maximumRequests: 1,
                                       profile: metrics.profile, assertContext: { try font.checkThread() })
        return gate
    }

    package func outline(_ resource: FontResource, _ size: DrawingPoints, _ glyph: GlyphID) throws -> [PathElement] {
        guard resource == metrics.identity.font else { throw ContractError.invalid("Font identity mismatch") }
        return try font.observe(glyph: glyph, pointSize: size).path
    }

    package func close() throws { try gate.close(); try font.close() }
}
