import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import XCTest
import SwiftMathModel
import SwiftMathContractFixtures
import SwiftMathSVG

final class SVGRendererTests: XCTestCase {
    private func point(_ x: Double, _ y: Double) throws -> MathPoint { try .init(x: DrawingPoints(x), y: DrawingPoints(y)) }
    private func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) throws -> MathRect {
        try .init(origin: point(x, y), width: DrawingPoints(w), height: DrawingPoints(h))
    }
    private let viewport = SVGRenderer.Viewport(width: 92, height: 66, baselineX: 15, baselineY: 53)
    private let red = SVGRenderer.Color(red: 1, green: 0, blue: 0, alpha: 0.5)
    private let clear = SVGRenderer.Color(red: 0, green: 0, blue: 0, alpha: 0)

    func testTransformClipRuleAndCubicPaths() throws {
        let base = try ContractFixtures.radicalBaselineDisplayList()
        let list = try DisplayList(profile: base.profile, resources: base.resources, metrics: base.metrics,
            producer: .manualContractFixture(id: "svg-controls"), operations: [
                .pushState,
                .transform(.init(a: 1, b: 0, c: 0, d: 1, translation: point(4, 3))),
                .transform(.init(a: 2, b: 0, c: 0, d: 2, translation: point(0, 0))),
                .clip(rect(0, 0, 4, 4)), .fillRule(rect(-5, -5, 20, 20), node: nil), .popState,
                .fillPath([.move(point(20, 1)), .cubic(control1: point(20, 7), control2: point(26, 7), end: point(26, 1)), .close], node: nil)
            ])
        let bytes = try SVGRenderer.render(list, viewport: viewport, foreground: red, background: clear) { _, _, _ in XCTFail("No glyph expected"); return [] }
        if let directory = ProcessInfo.processInfo.environment["SM06_SVG_EXAMPLE_DIR"] {
            let root = URL(fileURLWithPath: directory)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try bytes.write(to: root.appendingPathComponent("transforms.svg"))
        }
        let svg = try XCTUnwrap(String(data: bytes, encoding: .utf8))
        XCTAssertTrue(svg.contains("viewBox=\"0 0 92.0 66.0\""))
        XCTAssertTrue(svg.contains("matrix(1.0 0 0 -1.0 15.0 53.0)"))
        XCTAssertTrue(svg.contains("matrix(1.0 0 0 1.0 4.0 3.0)"))
        XCTAssertTrue(svg.contains("matrix(2.0 0 0 2.0 0 0)"))
        XCTAssertTrue(svg.contains("clipPathUnits=\"userSpaceOnUse\""))
        XCTAssertTrue(svg.contains("fill=\"rgb(100.0%,0%,0%)\" fill-opacity=\"0.5\""))
        XCTAssertTrue(svg.contains("C20.0 7.0 26.0 7.0 26.0 1.0"))
        XCTAssertTrue(XMLParser(data: bytes).parse())
        let scaled = try SVGRenderer.render(list, viewport: .init(width: 92, height: 66, baselineX: 15, baselineY: 53, scale: 2), foreground: red, background: clear) { _, _, _ in [] }
        XCTAssertTrue(String(decoding: scaled, as: UTF8.self).contains("matrix(2.0 0 0 -2.0 15.0 53.0)"))
    }

    func testExplicitPaintIsScopedAndRestoresCallerForeground() throws {
        let base = try ContractFixtures.radicalBaselineDisplayList()
        let list = try DisplayList(profile: base.profile, resources: base.resources, metrics: base.metrics,
            producer: .manualContractFixture(id: "svg-paint"), operations: [
                .fillRule(rect(0, 0, 1, 1), node: nil),
                .pushState, .setFillColor(.init(red: 0, green: 128, blue: 255, alpha: 128)),
                .fillRule(rect(1, 0, 1, 1), node: nil), .popState,
                .fillRule(rect(2, 0, 1, 1), node: nil)
            ])
        let data = try SVGRenderer.render(list, viewport: viewport, foreground: red, background: clear) { _, _, _ in [] }
        let svg = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(XMLParser(data: data).parse())
        XCTAssertTrue(svg.contains("fill=\"rgb(0%,50.19607843137255%,100.0%)\" fill-opacity=\"0.5019607843137255\""))
        XCTAssertTrue(svg.contains("</g></g><rect x=\"2.0\""))
    }

    func testEmptyGeometryAndDegenerateViewport() throws {
        let base = try ContractFixtures.radicalBaselineDisplayList()
        let zero = try MathRect(origin: point(0, 0), width: .zero, height: .zero)
        let metrics = try FormulaMetrics(advance: .zero, ascent: .zero, descent: .zero, mathAxis: .zero, inkBounds: zero)
        let list = try DisplayList(profile: base.profile, resources: base.resources, metrics: metrics, producer: .manualContractFixture(id: "empty-svg"), operations: [])
        let data = try SVGRenderer.render(list, viewport: .init(width: 4, height: 4, baselineX: 2, baselineY: 2), foreground: red, background: clear) { _, _, _ in XCTFail("No glyph expected"); return [] }
        XCTAssertTrue(XMLParser(data: data).parse())
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("<path"))
        XCTAssertThrowsError(try SVGRenderer.render(list, viewport: .init(width: 0, height: 0, baselineX: 0, baselineY: 0), foreground: red, background: clear) { _, _, _ in [] })
    }

    func testGlyphIdentityDeterminismAndFailure() throws {
        let list = try ContractFixtures.glyphRuleDisplayList()
        var calls = 0
        func render() throws -> Data {
            try SVGRenderer.render(list, viewport: viewport, foreground: red, background: clear) { resource, _, glyph in
                calls += 1
                XCTAssertEqual(resource, list.resources.fonts[0]); XCTAssertGreaterThan(glyph.rawValue, 0)
                return try [.move(point(0, 0)), .line(point(1, 0)), .line(point(1, 1)), .close]
            }
        }
        let first = try render(), second = try render()
        XCTAssertEqual(first, second); XCTAssertGreaterThan(calls, 0)
        let svg = try XCTUnwrap(String(data: first, encoding: .utf8))
        XCTAssertTrue(svg.contains("data-font-sha256=\"\(list.resources.fonts[0].binarySHA256.hex)\""))
        XCTAssertFalse(svg.contains("<text")); XCTAssertFalse(svg.contains("<image"))
        XCTAssertThrowsError(try SVGRenderer.render(list, viewport: viewport, foreground: red, background: clear) { _, _, _ in
            throw ContractError.invalid("outline failure")
        })
        XCTAssertThrowsError(try SVGRenderer.render(list, viewport: viewport, foreground: red, background: clear) { _, _, _ in
            try [.line(point(1, 1))]
        })
        let invalidColor = SVGRenderer.Color(red: .nan, green: 0, blue: 0, alpha: 1)
        XCTAssertThrowsError(try SVGRenderer.render(list, viewport: viewport, foreground: invalidColor, background: clear) { _, _, _ in [] })
        XCTAssertThrowsError(try SVGRenderer.render(list, viewport: .init(width: 0, height: 1, baselineX: 0, baselineY: 0), foreground: red, background: clear) { _, _, _ in [] })
    }
}
