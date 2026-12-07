import Foundation
import RhoeMathModel
import RhoeMathFontData
import RhoeMathCatalog
import RhoeMathKaTeXResources
import SwiftMathDigest

/// Prepares the existing W24 KaTeX metrics against the exact bundled faces.
/// Font handles remain in this owner and are never exposed to callers.
package final class FreeTypeKaTeXOwner {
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

    package init(registry: RegistrySnapshot) throws {
        let context = KaTeXPreparationContext.w24EverydaySource
        let operators = try registry.operatorDelimiterSelection()
        let tables = try registry.tableSelection()
        let authoring = try registry.authoringSelection()
        let features = try registry.featureSelection()
        let selection = operators.fontStyle
        let inventoryData = try Data(contentsOf: KaTeXFontAssets.inventoryURL)
        guard Digest.hex(Digest.sha256(inventoryData)) == Self.inventoryHash else {
            throw ContractError.invalid("KaTeX font inventory hash mismatch")
        }
        let inventory = try JSONDecoder().decode(Inventory.self, from: inventoryData)
        guard inventory.schemaVersion == 1, inventory.revision == KaTeXFontAssets.revision,
              inventory.commit == EngineContract.katexCommit, inventory.profile == LayoutProfile.katex019.rawValue else {
            throw ContractError.invalid("KaTeX font inventory identity mismatch")
        }
        var native: [FontID: FreeTypeOutlineFont] = [:]
        var resources: [FontResource] = []
        var prepared: [KaTeXFace: [UInt32: PreparedKaTeXGlyph]] = [:]
        let selectedFaces = KaTeXMetrics.preparationFaces(context: context, selection: selection, operatorSelection: operators)
        for face in selectedFaces {
            guard let entry = inventory.files.first(where: { $0.path == "Fonts/" + face.fileName }),
                  let url = KaTeXFontAssets.fontURL(fileName: face.fileName) else {
                throw ContractError.invalid("Missing exact KaTeX face: " + face.rawValue)
            }
            let data = try Data(contentsOf: url)
            guard data.count == entry.bytes, Digest.hex(Digest.sha256(data)) == entry.sha256 else {
                throw ContractError.invalid("KaTeX font binary hash/size mismatch")
            }
            let sfnt = try SFNTIdentity(bytes: Array(data))
            let resource = try FontResource(id: face.fontID, binarySHA256: SHA256Digest(entry.sha256), faceIndex: 0,
                postScriptName: "KaTeX_" + face.rawValue, glyphCount: UInt32(sfnt.glyphCount), unitsPerEm: sfnt.unitsPerEm)
            let font = try FreeTypeOutlineFont(bytes: data, resource: resource)
            var glyphs: [UInt32: PreparedKaTeXGlyph] = [:]
            for scalar in KaTeXMetrics.preparationScalars(face: face, context: context, selection: selection, operatorSelection: operators) {
                guard let expectedAdvance = KaTeXMetrics.physicalAdvance(scalar, face: face) else {
                    throw ContractError.invalid("Unprepared KaTeX scalar")
                }
                let glyph = try font.glyph(for: scalar)
                let observation = try font.observe(glyph: glyph, pointSize: DrawingPoints(1000))
                let em = Double(resource.unitsPerEm)
                guard abs(observation.advance / em - expectedAdvance) <= 0.000001 else {
                    throw ContractError.invalid("Pinned KaTeX/native advance mismatch")
                }
                glyphs[scalar] = try PreparedKaTeXGlyph(glyph: glyph, inkX: observation.inkX / em,
                    inkY: observation.inkY / em, inkWidth: observation.inkWidth / em, inkHeight: observation.inkHeight / em)
            }
            resources.append(resource); native[face.fontID] = font; prepared[face] = glyphs
        }
        let closure = try FontClosure(resolution: .katexCompatibility(commit: EngineContract.katexCommit,
            inventorySHA256: SHA256Digest(Self.inventoryHash)), fonts: resources, stage: .observed)
        self.metrics = try PreparedKaTeXMetrics(closure: closure, glyphs: prepared, context: context,
            selection: selection, operatorSelection: operators, tableSelection: tables,
            authoringSelection: authoring, featureSelection: features)
        self.closure = closure
        self.faces = native
    }

    /// Prepare the same explicitly selected shared-text inventory used by the existing layout.
    package func prepareSharedTextSpaces() throws -> PreparedStyledTextSpaces {
        let candidates: [KaTeXFace] = [.main, .mainBold, .mainItalic, .mainBoldItalic,
                                       .sansSerif, .sansSerifBold, .sansSerifItalic, .typewriter, .ams]
        var spaces: [FontID: PreparedTextSpace] = [:]
        var allGlyphs: [FontID: [UInt32: PreparedStyledTextGlyph]] = [:]
        for face in candidates where closure.fonts.contains(where: { $0.id == face.fontID }) {
            let font = try self.face(for: face.fontID)
            guard let resource = closure.fonts.first(where: { $0.id == face.fontID }) else {
                throw ContractError.invalid("Missing KaTeX text font resource")
            }
            let em = Double(resource.unitsPerEm)
            let blank = try font.glyph(for: 0x00a0)
            let blankMetrics = try font.observe(glyph: blank, pointSize: DrawingPoints(1000))
            guard blankMetrics.advance > 0, blankMetrics.inkWidth == 0, blankMetrics.inkHeight == 0 else {
                throw ContractError.invalid("Pinned NBSP is not a positive-advance blank")
            }
            spaces[face.fontID] = try PreparedTextSpace(resources: closure, font: face.fontID,
                                                       glyph: blank, advanceEm: blankMetrics.advance / em)
            let scalars = Array(UInt32(33)...UInt32(126)) + [UInt32(0x00a3)]
                + SharedTextUnicodeV9.accentScalars.sorted() + SharedTextUnicodeV11.dotlessScalars.sorted()
                + SharedTextUnicodeV12.addedAccentScalars.sorted()
                + SharedTextUnicodeV15.symbolScalars.union(SharedTextUnicodeV15.additionalAccentScalars).subtracting([0x00a3, 0x0131, 0x0237]).sorted()
            var records: [UInt32: PreparedStyledTextGlyph] = [:]
            for scalar in scalars {
                let dotlessAdvance = face == .mainItalic ? SharedTextUnicodeV11.mainItalicPhysicalAdvance(for: scalar) : nil
                let physicalAdvance: Double? = face == .main && scalar == 0x00b0 ? 0.5 : dotlessAdvance
                let metricScalar: UInt32 = dotlessAdvance == nil ? scalar : 77
                guard let raw = KaTeXMetrics.character(metricScalar, face: face),
                      let glyph = try? font.glyph(for: scalar) else { continue }
                let observation = try font.observe(glyph: glyph, pointSize: DrawingPoints(1000))
                let advance = observation.advance / em
                guard abs((physicalAdvance ?? raw.advance) - advance) <= (physicalAdvance == nil ? 0.0011 : 0.000001) else { continue }
                records[scalar] = try PreparedStyledTextGlyph(font: face.fontID, scalar: scalar, glyph: glyph,
                    advanceEm: advance, inkX: observation.inkX / em, inkY: observation.inkY / em,
                    inkWidth: observation.inkWidth / em, inkHeight: observation.inkHeight / em,
                    sharedV8Accent: false, sharedV9Accent: true, sharedV11Dotless: true, sharedV12Accents: true, sharedV15Symbols: true,
                    compatibilityMetricScalar: metricScalar)
            }
            allGlyphs[face.fontID] = records
        }
        return try PreparedStyledTextSpaces(resources: closure, spaces: spaces, glyphs: allGlyphs,
            unicodeSelection: true, sharedV8Accents: false, sharedV9Accents: true, sharedV11Dotless: true, sharedV12Accents: true)
    }

    package func face(for id: FontID) throws -> FreeTypeOutlineFont {
        guard let face = faces[id] else { throw ContractError.invalid("Unknown or closed KaTeX font") }
        return face
    }
    package func close() throws {
        for face in faces.values { try face.close() }
        faces.removeAll()
    }
}
