import Foundation
import CHarfBuzz
import SwiftMathModel

/// Both shaper and outline provider own the same verified immutable font bytes.
package final class HarfBuzzTextFace {
    private let outlineFont: FreeTypeOutlineFont
    private let resource: FontResource
    private let font: OpaquePointer
    private let size: Double
    private var closed = false

    package init(bytes: Data, face: OpenTypeTextFace, size: DrawingPoints) throws {
        let resource = try face.resource()
        let outlines = try FreeTypeOutlineFont(bytes: bytes, resource: resource)
        guard size.value > 0, size.value <= 4096 else { throw ContractError.invalid("Invalid text size") }
        let blob = bytes.withUnsafeBytes { raw in
            hb_blob_create(raw.baseAddress?.assumingMemoryBound(to: CChar.self), UInt32(raw.count), HB_MEMORY_MODE_DUPLICATE, nil, nil)
        }
        guard let blob else { throw ContractError.invalid("HarfBuzz could not allocate font blob") }
        defer { hb_blob_destroy(blob) }
        guard let hbFace = hb_face_create(blob, resource.faceIndex) else { throw ContractError.invalid("HarfBuzz face unavailable") }
        defer { hb_face_destroy(hbFace) }
        guard hb_face_get_upem(hbFace) == UInt32(resource.unitsPerEm), hb_face_get_glyph_count(hbFace) == resource.glyphCount,
              let hbFont = hb_font_create(hbFace) else { throw ContractError.invalid("HarfBuzz font identity mismatch") }
        hb_ot_font_set_funcs(hbFont)
        hb_font_set_scale(hbFont, Int32(resource.unitsPerEm), Int32(resource.unitsPerEm))
        self.outlineFont = outlines; self.resource = resource; self.font = hbFont; self.size = size.value
    }
    deinit { hb_font_destroy(font) }

    package func shape(_ text: String) throws -> SharedTextShapedRun {
        try outlineFont.checkThread()
        let units = Array(text.utf16)
        guard !closed, !units.isEmpty, units.count <= 1024,
              let buffer = hb_buffer_create() else { throw ContractError.invalid("Invalid HarfBuzz text request") }
        defer { hb_buffer_destroy(buffer) }
        units.withUnsafeBufferPointer { hb_buffer_add_utf16(buffer, $0.baseAddress, Int32($0.count), 0, Int32($0.count)) }
        hb_buffer_guess_segment_properties(buffer)
        guard hb_buffer_get_direction(buffer) == HB_DIRECTION_LTR else { throw ContractError.invalid("Unselected text direction") }
        hb_shape(font, buffer, nil, 0)
        var infoCount: UInt32 = 0, positionCount: UInt32 = 0
        guard let infos = hb_buffer_get_glyph_infos(buffer, &infoCount),
              let positions = hb_buffer_get_glyph_positions(buffer, &positionCount),
              infoCount == positionCount, infoCount > 0, infoCount <= 1024 else { throw ContractError.invalid("Invalid HarfBuzz glyph count") }
        var extents = hb_font_extents_t()
        guard hb_font_get_h_extents(font, &extents) != 0 else { throw ContractError.invalid("Missing HarfBuzz font metrics") }
        let scale = size / Double(resource.unitsPerEm)
        var cursorX = 0.0, cursorY = 0.0, result: [SharedTextShapedGlyph] = []
        for i in 0..<Int(infoCount) {
            let id = infos[i].codepoint, cluster = Int(infos[i].cluster), position = positions[i]
            guard id != 0 else { throw SharedTextShapingFailure("Selected text face has no glyph for this input") }
            guard id < resource.glyphCount, id <= UInt32(UInt16.max), cluster < units.count else {
                throw ContractError.invalid("Invalid HarfBuzz glyph or cluster")
            }
            let glyph = GlyphID(rawValue: UInt16(id))
            let ink = try outlineFont.observe(glyph: glyph, pointSize: DrawingPoints(size))
            let x = cursorX + Double(position.x_offset) * scale, y = cursorY + Double(position.y_offset) * scale
            let advance = Double(position.x_advance) * scale
            result.append(.init(id: glyph, utf16Index: cluster, x: x, y: y, advance: advance,
                                inkX: ink.inkX * scale, inkY: ink.inkY * scale,
                                inkWidth: ink.inkWidth * scale, inkHeight: ink.inkHeight * scale))
            cursorX += advance; cursorY += Double(position.y_advance) * scale
        }
        guard cursorX.isFinite, cursorX >= 0 else { throw ContractError.invalid("Invalid HarfBuzz advance") }
        var xHeight: hb_position_t = 0
        guard hb_ot_metrics_get_position(font, HB_OT_METRICS_TAG_X_HEIGHT, &xHeight) != 0, xHeight > 0 else {
            throw SharedTextShapingFailure("Selected text face lacks a verified x-height")
        }
        return .init(face: resource, glyphs: result, width: cursorX,
                     ascent: Double(extents.ascender) * scale, descent: -Double(extents.descender) * scale,
                     xHeight: Double(xHeight) * scale)
    }

    package func outline(size: DrawingPoints, glyph: GlyphID) throws -> [PathElement] {
        guard !closed else { throw ContractError.invalid("Closed HarfBuzz face") }
        return try outlineFont.observe(glyph: glyph, pointSize: size).path
    }
    package func close() throws { try outlineFont.close(); closed = true }
}
