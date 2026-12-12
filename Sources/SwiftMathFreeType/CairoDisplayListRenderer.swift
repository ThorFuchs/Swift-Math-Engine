import Foundation
import CCairo
import SwiftMathModel

/// Replays the already-laid-out display list into a Cairo image or PDF surface.
/// Cairo never receives a font handle: glyphs are the verified provider's paths.
package enum CairoDisplayListRenderer {
    package enum Format { case png(pixelsPerPoint: Double), pdf }
    private static let maximumOutputBytes = 256 * 1024 * 1024

    package static func render(_ list: DisplayList, frame: FormulaViewportGeometry,
                               color: (Double, Double, Double, Double),
                               background: (Double, Double, Double, Double) = (0, 0, 0, 0), format: Format, maxPixels: Int,
                               outline: (FontResource, DrawingPoints, GlyphID) throws -> [PathElement]) throws -> Data {
        let output = CairoOutput(limit: maximumOutputBytes)
        let context = Unmanaged.passRetained(output).toOpaque()
        defer { Unmanaged<CairoOutput>.fromOpaque(context).release() }

        let surface: OpaquePointer
        let scale: Double
        switch format {
        case .pdf:
            scale = 1
            guard let created = cairo_pdf_surface_create_for_stream(cairoWrite, context, frame.width, frame.height) else {
                throw ContractError.invalid("Unable to create PDF surface")
            }
            surface = created
        case .png(let pixelsPerPoint):
            guard pixelsPerPoint.isFinite, pixelsPerPoint > 0, pixelsPerPoint <= 8,
                  (1...67_108_864).contains(maxPixels) else { throw ContractError.invalid("Invalid PNG scale or pixel limit") }
            let width = ceil(frame.width * pixelsPerPoint), height = ceil(frame.height * pixelsPerPoint)
            guard width.isFinite, height.isFinite, width >= 1, height >= 1,
                  width <= 16_384, height <= 16_384, width * height <= Double(maxPixels) else {
                throw ContractError.limitExceeded("PNG dimensions or pixel limit")
            }
            scale = pixelsPerPoint
            guard let created = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, Int32(width), Int32(height)) else {
                throw ContractError.invalid("Unable to create PNG surface")
            }
            surface = created
        }
        defer { cairo_surface_destroy(surface) }
        guard cairo_surface_status(surface) == CAIRO_STATUS_SUCCESS else { throw ContractError.invalid("Unable to initialize Cairo surface") }
        let isPDF: Bool
        if case .pdf = format { isPDF = true } else { isPDF = false }
        try draw(list, surface: surface, frame: frame, color: color, background: background, scale: scale, finishPage: isPDF, outline: outline)
        switch format {
        case .png:
            guard cairo_surface_write_to_png_stream(surface, cairoWrite, context) == CAIRO_STATUS_SUCCESS else {
                throw ContractError.invalid("PNG encoding failed or exceeded its output limit")
            }
        case .pdf:
            cairo_surface_finish(surface)
            guard cairo_surface_status(surface) == CAIRO_STATUS_SUCCESS else {
                throw ContractError.invalid("PDF encoding failed or exceeded its output limit")
            }
        }
        guard !output.overflow, !output.data.isEmpty else { throw ContractError.invalid("Empty or oversized drawing output") }
        return output.data
    }

    private static func draw(_ list: DisplayList, surface: OpaquePointer, frame: FormulaViewportGeometry,
                             color: (Double, Double, Double, Double), background: (Double, Double, Double, Double),
                             scale: Double, finishPage: Bool,
                             outline: (FontResource, DrawingPoints, GlyphID) throws -> [PathElement]) throws {
        guard let context = cairo_create(surface) else { throw ContractError.invalid("Unable to create Cairo drawing context") }
        defer { cairo_destroy(context) }
        guard cairo_status(context) == CAIRO_STATUS_SUCCESS else { throw ContractError.invalid("Unable to initialize Cairo drawing context") }
        if background.3 > 0 {
            cairo_set_source_rgba(context, background.0, background.1, background.2, background.3)
            cairo_paint(context)
        }
        cairo_translate(context, frame.baselineX * scale, frame.baselineY * scale)
        cairo_scale(context, scale, -scale)
        cairo_set_source_rgba(context, color.0, color.1, color.2, color.3)
        cairo_set_fill_rule(context, CAIRO_FILL_RULE_WINDING)
        var remaining = list.budgets.drawOperations
        func path(_ elements: [PathElement]) throws {
            guard elements.count <= remaining else { throw ContractError.limitExceeded("Drawing outline elements") }
            remaining -= elements.count
            cairo_new_path(context)
            var started = false
            for element in elements {
                switch element {
                case .move(let point):
                    started = true; cairo_move_to(context, point.x.value, point.y.value)
                case .line(let point):
                    guard started else { throw ContractError.invalid("Drawing path lacks a move") }
                    cairo_line_to(context, point.x.value, point.y.value)
                case .cubic(let first, let second, let end):
                    guard started else { throw ContractError.invalid("Drawing path lacks a move") }
                    cairo_curve_to(context, first.x.value, first.y.value, second.x.value, second.y.value, end.x.value, end.y.value)
                case .close:
                    guard started else { throw ContractError.invalid("Drawing path lacks a move") }
                    cairo_close_path(context)
                }
            }
        }
        for operation in list.operations {
            switch operation {
            case .pushState: cairo_save(context)
            case .popState: cairo_restore(context)
            case .setFillColor(let color):
                cairo_set_source_rgba(context, Double(color.red) / 255, Double(color.green) / 255,
                                      Double(color.blue) / 255, Double(color.alpha) / 255)
            case .transform(let transform):
                var matrix = cairo_matrix_t(xx: transform.a, yx: transform.b, xy: transform.c, yy: transform.d,
                                            x0: transform.translation.x.value, y0: transform.translation.y.value)
                cairo_transform(context, &matrix)
            case .clip(let rect):
                cairo_rectangle(context, rect.origin.x.value, rect.origin.y.value, rect.width.value, rect.height.value)
                cairo_clip(context)
            case .fillRule(let rect, _):
                cairo_rectangle(context, rect.origin.x.value, rect.origin.y.value, rect.width.value, rect.height.value)
                cairo_fill(context)
            case .fillPath(let elements, _):
                try path(elements); cairo_fill(context)
            case .glyphs(let run):
                guard let resource = list.resources.fonts.first(where: { $0.id == run.font }) else {
                    throw ContractError.invalid("Unknown drawing font")
                }
                for glyph in run.glyphs {
                    let elements = try outline(resource, run.pointSize, glyph.glyph)
                    guard !elements.isEmpty else { continue }
                    cairo_save(context)
                    do {
                        cairo_translate(context, glyph.position.x.value, glyph.position.y.value)
                        try path(elements); cairo_fill(context)
                    } catch {
                        cairo_restore(context); throw error
                    }
                    cairo_restore(context)
                }
            }
            guard cairo_status(context) == CAIRO_STATUS_SUCCESS else { throw ContractError.invalid("Cairo display-list replay failed") }
        }
        if finishPage { cairo_show_page(context) }
        guard cairo_status(context) == CAIRO_STATUS_SUCCESS else { throw ContractError.invalid("Cairo page finalization failed") }
    }
}

private final class CairoOutput {
    let limit: Int
    var data = Data()
    var overflow = false
    init(limit: Int) { self.limit = limit }
}

private func cairoWrite(_ context: UnsafeMutableRawPointer?, _ bytes: UnsafePointer<UInt8>?, _ length: UInt32) -> cairo_status_t {
    guard let context else { return CAIRO_STATUS_WRITE_ERROR }
    if length == 0 { return CAIRO_STATUS_SUCCESS }
    guard let bytes else { return CAIRO_STATUS_WRITE_ERROR }
    let output = Unmanaged<CairoOutput>.fromOpaque(context).takeUnretainedValue()
    guard Int(length) <= output.limit - output.data.count else { output.overflow = true; return CAIRO_STATUS_WRITE_ERROR }
    output.data.append(bytes, count: Int(length))
    return CAIRO_STATUS_SUCCESS
}
