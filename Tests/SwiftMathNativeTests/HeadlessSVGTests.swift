import Foundation
import XCTest
import SwiftMathNative

/// SVG output draws the same display list as PDF and PNG, as outlines.
final class HeadlessSVGTests: XCTestCase {
    func testSVGOnEveryBackend() throws {
        let engine = HeadlessEngine()
        for backend in [HeadlessBackend.kaTeXFonts, .openType, .ibmPlex] {
            for source in [#"\frac{a}{b}+\sqrt{x^2}"#, #"\text{area } \pi r^2"#] {
                let svg = try engine.render(.init(tex: source, output: .svg(backend)))
                let pdf = try engine.render(.init(tex: source, output: .pdf(backend)))
                XCTAssertEqual(svg.mediaType, "image/svg+xml")
                XCTAssertTrue(String(decoding: svg.data, as: UTF8.self).hasPrefix("<svg"))
                XCTAssertTrue(String(decoding: svg.data, as: UTF8.self).contains("<path"))
                XCTAssertEqual(svg.metrics, pdf.metrics)
                XCTAssertEqual(svg.viewport?.width, pdf.viewport?.width)
            }
        }
    }
}
