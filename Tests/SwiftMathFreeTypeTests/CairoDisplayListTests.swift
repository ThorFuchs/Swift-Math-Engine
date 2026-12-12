import Foundation
import XCTest
import CCairo
import SwiftMathModel
import SwiftMathContractFixtures
@testable import SwiftMathFreeType

final class CairoDisplayListTests: XCTestCase {
    private func point(_ x: Double, _ y: Double) throws -> MathPoint {
        try .init(x: DrawingPoints(x), y: DrawingPoints(y))
    }
    private func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) throws -> MathRect {
        try .init(origin: point(x, y), width: DrawingPoints(width), height: DrawingPoints(height))
    }
    func testOutlineFailureDoesNotPoisonLaterRendering() throws {
        let list = try ContractFixtures.glyphRuleDisplayList()
        let frame = try FormulaViewportGeometry(metrics: list.metrics, padding: 2)
        XCTAssertThrowsError(try CairoDisplayListRenderer.render(list, frame: frame, color: (0, 0, 0, 1),
                                                                  format: .pdf, maxPixels: 100_000) { _, _, _ in
            throw ContractError.invalid("Expected outline failure")
        })
        let png = try CairoDisplayListRenderer.render(list, frame: frame, color: (0, 0, 0, 1),
                                                       format: .png(pixelsPerPoint: 1), maxPixels: 100_000) { _, _, _ in
            try [.move(point(0, 0)), .line(point(1, 0)), .line(point(1, 1)), .close]
        }
        XCTAssertEqual(Array(png.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
    }

    func testExplicitPaintRestoresDefaultForeground() throws {
        let base = try ContractFixtures.radicalBaselineDisplayList()
        let metrics = try FormulaMetrics(advance: DrawingPoints(40), ascent: DrawingPoints(40), descent: .zero,
                                         mathAxis: .zero, inkBounds: rect(0, 0, 0, 0))
        let list = try DisplayList(profile: base.profile, resources: base.resources, metrics: metrics,
            producer: .manualContractFixture(id: "cairo-color"), operations: [
                .fillRule(rect(0, 0, 10, 10), node: nil),
                .pushState, .setFillColor(.init(red: 255, green: 0, blue: 0)),
                .fillRule(rect(15, 0, 10, 10), node: nil), .popState,
                .fillRule(rect(30, 0, 10, 10), node: nil)
            ])
        let frame = try FormulaViewportGeometry(metrics: metrics)
        let png = try CairoDisplayListRenderer.render(list, frame: frame, color: (0, 0, 1, 1),
                                                       format: .png(pixelsPerPoint: 1), maxPixels: 1600) { _, _, _ in [] }
        let reader = PNGInput(png), pointer = Unmanaged.passRetained(reader).toOpaque()
        defer { Unmanaged<PNGInput>.fromOpaque(pointer).release() }
        let surface = try XCTUnwrap(cairo_image_surface_create_from_png_stream(readPNG, pointer))
        defer { cairo_surface_destroy(surface) }
        cairo_surface_flush(surface)
        let pixels = try XCTUnwrap(cairo_image_surface_get_data(surface))
        let stride = Int(cairo_image_surface_get_stride(surface))
        func pixel(_ x: Int) -> UInt32 {
            pixels.advanced(by: 35 * stride + x * 4).withMemoryRebound(to: UInt32.self, capacity: 1) { $0.pointee }
        }
        XCTAssertEqual(pixel(5) & 0x00ffffff, 0x000000ff)
        XCTAssertEqual(pixel(20) & 0x00ffffff, 0x00ff0000)
        XCTAssertEqual(pixel(35) & 0x00ffffff, 0x000000ff)
    }

    func testTransformClipAndRestoredState() throws {
        let base = try ContractFixtures.radicalBaselineDisplayList()
        let metrics = try FormulaMetrics(advance: DrawingPoints(40), ascent: DrawingPoints(40), descent: .zero,
                                         mathAxis: .zero, inkBounds: rect(0, 0, 0, 0))
        let list = try DisplayList(profile: base.profile, resources: base.resources, metrics: metrics,
            producer: .manualContractFixture(id: "cairo-transform-clip"), operations: [
                .pushState,
                .transform(.init(a: 1, b: 0, c: 0, d: 1, translation: point(4, 3))),
                .transform(.init(a: 2, b: 0, c: 0, d: 2, translation: point(0, 0))),
                .clip(rect(0, 0, 4, 4)),
                .fillRule(rect(-5, -5, 20, 20), node: nil),
                .popState,
                .fillRule(rect(20, 1, 3, 3), node: nil)
            ])
        let frame = try FormulaViewportGeometry(metrics: metrics)
        let png = try CairoDisplayListRenderer.render(list, frame: frame, color: (1, 0, 0, 0.5),
                                                       format: .png(pixelsPerPoint: 1), maxPixels: 1600) { _, _, _ in
            XCTFail("No glyph expected"); return []
        }
        let reader = PNGInput(png)
        let pointer = Unmanaged.passRetained(reader).toOpaque()
        defer { Unmanaged<PNGInput>.fromOpaque(pointer).release() }
        let surface = try XCTUnwrap(cairo_image_surface_create_from_png_stream(readPNG, pointer))
        defer { cairo_surface_destroy(surface) }
        XCTAssertEqual(cairo_surface_status(surface), CAIRO_STATUS_SUCCESS)
        XCTAssertEqual(cairo_image_surface_get_width(surface), 40)
        XCTAssertEqual(cairo_image_surface_get_height(surface), 40)
        cairo_surface_flush(surface)
        let pixels = try XCTUnwrap(cairo_image_surface_get_data(surface))
        let stride = Int(cairo_image_surface_get_stride(surface))
        func pixel(_ x: Int, _ y: Int) -> UInt32 {
            pixels.advanced(by: y * stride + x * 4).withMemoryRebound(to: UInt32.self, capacity: 1) { $0.pointee }
        }
        XCTAssertEqual(pixel(2, 32) >> 24, 0, "Clip must exclude the outside pixel")
        XCTAssertTrue((126...129).contains(pixel(6, 32) >> 24), "Transformed clip must retain the inside pixel")
        XCTAssertEqual(pixel(13, 32) >> 24, 0, "Clip must end at the transformed boundary")
        XCTAssertTrue((126...129).contains(pixel(21, 37) >> 24), "Pop must restore the original state")
        XCTAssertGreaterThan((pixel(6, 32) >> 16) & 255, 100, "Foreground must remain red")
    }
}

private final class PNGInput {
    let bytes: [UInt8]
    var offset = 0
    init(_ data: Data) { bytes = Array(data) }
}
private func readPNG(_ context: UnsafeMutableRawPointer?, _ destination: UnsafeMutablePointer<UInt8>?, _ length: UInt32) -> cairo_status_t {
    guard let context, let destination else { return CAIRO_STATUS_READ_ERROR }
    let input = Unmanaged<PNGInput>.fromOpaque(context).takeUnretainedValue()
    let count = Int(length)
    guard count <= input.bytes.count - input.offset else { return CAIRO_STATUS_READ_ERROR }
    input.bytes.withUnsafeBufferPointer { buffer in
        if let source = buffer.baseAddress { destination.update(from: source.advanced(by: input.offset), count: count) }
    }
    input.offset += count
    return CAIRO_STATUS_SUCCESS
}
