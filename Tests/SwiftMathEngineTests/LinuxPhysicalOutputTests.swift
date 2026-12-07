#if os(Linux)
import Foundation
import XCTest
import SwiftMathEngine

final class LinuxPhysicalOutputTests: XCTestCase {
    func testOneLayoutExportsAllFormatsForBothProfiles() throws {
        let engine = MathEngine()
        var compileOptions = MathCompileOptions()
        compileOptions.macroSet = MathMacroSet([.init(source: #"\def\half#1{\frac{#1}{2}}"#, documentID: "caller")])
        let expression = try engine.compile(#"\sqrt{\half{x}}+y^2"#, options: compileOptions)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let artifacts = try engine.withLayout(expression, options: options,
                                                   outputs: [.svg, .png(pixelsPerPoint: 2), .pdf]) { $0 }
            XCTAssertEqual(artifacts.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            XCTAssertTrue(String(decoding: artifacts[0].data, as: UTF8.self).contains("<path"))
            let png = artifacts[1].data
            XCTAssertEqual(Array(png.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
            guard png.count >= 24 else { XCTFail("PNG header is truncated"); continue }
            func integer(_ offset: Int) -> Int { png[offset..<(offset + 4)].reduce(0) { ($0 << 8) | Int($1) } }
            XCTAssertEqual(integer(16), Int(ceil(artifacts[1].width * 2)))
            XCTAssertEqual(integer(20), Int(ceil(artifacts[1].height * 2)))
            XCTAssertTrue(artifacts[2].data.starts(with: Array("%PDF".utf8)))
            XCTAssertTrue(String(decoding: artifacts[2].data.suffix(64), as: UTF8.self).contains("%%EOF"))
            for result in artifacts.dropFirst() {
                XCTAssertEqual(result.width, artifacts[0].width)
                XCTAssertEqual(result.height, artifacts[0].height)
                XCTAssertEqual(result.baseline, artifacts[0].baseline)
                XCTAssertEqual(result.fonts, artifacts[0].fonts)
            }
        }
    }

    func testRasterLimitsAndRecovery() throws {
        let engine = MathEngine()
        let expression = try engine.compile(#"\frac{x}{2}"#)
        for scale in [0.0, -1.0, 9.0, .nan, .infinity] {
            XCTAssertThrowsError(try engine.png(expression, pixelsPerPoint: scale))
        }
        var limited = MathLayoutOptions(); limited.maxPixels = 1
        var called = false
        XCTAssertThrowsError(try engine.withLayout(expression, options: limited,
                                                    outputs: [.svg, .png(pixelsPerPoint: 2)]) { _ in called = true })
        XCTAssertFalse(called)
        XCTAssertTrue(try engine.pdf(expression).starts(with: Array("%PDF".utf8)))
        XCTAssertTrue(try engine.png(expression).starts(with: [137, 80, 78, 71, 13, 10, 26, 10]))
    }
    func testEmptyAndUnsupportedPlainCompilation() throws {
        let engine = MathEngine()
        let empty = try engine.compile("")
        let outputs = try engine.withLayout(empty, outputs: [.png(pixelsPerPoint: 1), .pdf]) { $0 }
        XCTAssertEqual(outputs[0].width, 4)
        XCTAssertEqual(outputs[0].height, 4)
        XCTAssertEqual(Array(outputs[0].data.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
        XCTAssertTrue(outputs[1].data.starts(with: Array("%PDF".utf8)))
        var noPadding = MathLayoutOptions(); noPadding.padding = 0
        XCTAssertThrowsError(try engine.png(empty, options: noPadding))
        var plain = MathCompileOptions(); plain.macros = .disabled
        let plainExpression = try engine.compile("x", options: plain)
        XCTAssertThrowsError(try engine.pdf(plainExpression)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
    }

}
#endif
