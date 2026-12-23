import Foundation
import SwiftMathModel
import Typography

/// One pinned text face, shaped by Swift-Typography (#20, M3) and drawn from the same
/// verified bytes. Swift-Typography shapes with HarfBuzz on Linux; the script is left
/// to HarfBuzz (`TextScript.automatic`), as a formula's text mixes scripts and symbols.
package final class TypographyTextFace {
    private let outlineFont: FreeTypeOutlineFont
    private let face: OutlineFace
    private let resource: FontResource
    private let size: Double
    private var closed = false

    package init(bytes: Data, face: OpenTypeTextFace, size: DrawingPoints) throws {
        let resource = try face.resource()
        let outlines = try FreeTypeOutlineFont(bytes: bytes, resource: resource)
        guard size.value > 0, size.value <= 4096, let typography = outlines.typographyFace else {
            throw ContractError.invalid("Invalid text size or face")
        }
        self.outlineFont = outlines; self.face = typography; self.resource = resource; self.size = size.value
    }

    package func shape(_ text: String) throws -> SharedTextShapedRun {
        try outlineFont.checkThread()
        let units = Array(text.utf16)
        guard !closed, !units.isEmpty, units.count <= 1024 else { throw ContractError.invalid("Invalid text request") }
        let run: ShapedGlyphRun
        do { run = try face.shape(text, script: .automatic) } catch {
            switch error {
            case .shaping(.missingGlyph), .shaping(.unsupportedScalar):
                throw SharedTextShapingFailure("Selected text face has no glyph for this input")
            default:
                throw ContractError.invalid("Swift-Typography could not shape the text: \(error)")
            }
        }
        guard !run.glyphs.isEmpty, run.glyphs.count <= 1024 else { throw ContractError.invalid("Invalid shaped glyph count") }
        let scale = size / Double(resource.unitsPerEm)
        var cursorX = 0.0, cursorY = 0.0, result: [SharedTextShapedGlyph] = []
        for shaped in run.glyphs {
            let cluster = shaped.utf16Range.lowerBound
            guard UInt32(shaped.glyphID) < resource.glyphCount, cluster < units.count else {
                throw ContractError.invalid("Invalid shaped glyph or cluster")
            }
            let glyph = GlyphID(rawValue: shaped.glyphID)
            let ink = try outlineFont.observe(glyph: glyph, pointSize: DrawingPoints(size))
            let x = cursorX + shaped.xOffset * scale, y = cursorY + shaped.yOffset * scale
            let advance = shaped.xAdvance * scale
            result.append(.init(id: glyph, utf16Index: cluster, x: x, y: y, advance: advance,
                                inkX: ink.inkX * scale, inkY: ink.inkY * scale,
                                inkWidth: ink.inkWidth * scale, inkHeight: ink.inkHeight * scale))
            cursorX += advance; cursorY += shaped.yAdvance * scale
        }
        guard cursorX.isFinite, cursorX >= 0 else { throw ContractError.invalid("Invalid shaped advance") }
        guard let xHeight = face.metrics.xHeight, xHeight > 0 else {
            throw SharedTextShapingFailure("Selected text face lacks a verified x-height")
        }
        return .init(face: resource, glyphs: result, width: cursorX,
                     ascent: face.metrics.ascender * scale, descent: -face.metrics.descender * scale,
                     xHeight: xHeight * scale)
    }

    package func outline(size: DrawingPoints, glyph: GlyphID) throws -> [PathElement] {
        guard !closed else { throw ContractError.invalid("Closed text face") }
        return try outlineFont.observe(glyph: glyph, pointSize: size).path
    }
    package func close() throws { try outlineFont.close(); closed = true }
}
