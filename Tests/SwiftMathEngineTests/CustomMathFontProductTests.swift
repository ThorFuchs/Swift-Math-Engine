import Foundation
import XCTest
import SwiftMathEngine

private struct SuppliedTestFont: MathFontProvider {
    let data: Data
    var textFaces: [MathTextFace: Data] = [:]
    func mathFontData() throws -> Data { data }
    func textFontData(for face: MathTextFace) throws -> Data? { textFaces[face] }
}

final class CustomMathFontProductTests: XCTestCase {
    func testTwoSuppliedMathFontsUseTheirOwnResources() throws {
        #if os(macOS)
        let env = ProcessInfo.processInfo.environment
        let paths = [env["SM075_TEST_MATH_FONT_1"] ?? "/usr/local/texlive/2025/texmf-dist/fonts/opentype/public/lm-math/latinmodern-math.otf",
                     env["SM075_TEST_MATH_FONT_2"] ?? "/usr/local/texlive/2025/texmf-dist/fonts/opentype/public/libertinus-fonts/LibertinusMath-Regular.otf"]
        guard paths.allSatisfy({ FileManager.default.fileExists(atPath: $0) }) else { throw XCTSkip("Two independent test fonts are not available") }
        let fonts = try paths.map { SuppliedTestFont(data: try Data(contentsOf: URL(fileURLWithPath: $0))) }
        let engine = MathEngine(), expression = try engine.compile(#"\frac{x^2+1}{y}"#)
        let core = try engine.mathMLCore(expression).markup
        var observations: [MathRenderedOutput] = []
        for font in fonts {
            var options = MathLayoutOptions(); options.profile = .openTypeMath; options.fontProvider = font
            let rendered = try engine.withLayout(expression, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            XCTAssertEqual(rendered.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            XCTAssertTrue(String(decoding: rendered[0].data, as: UTF8.self).contains("<path"))
            XCTAssertEqual(rendered[0].fonts.count, 1)
            XCTAssertEqual(try engine.mathMLCore(expression).markup, core)
            observations.append(rendered[0])
        }
        for font in fonts {
            var options = MathLayoutOptions(); options.profile = .openTypeMath; options.fontProvider = font
            for source in [#"x+1"#, #"\sqrt{\frac{x}{y}}"#, #"x_i^n"#, #"\sum_{i}^{n}"#,
                           #"\left(\frac{x}{y}\right)"#, #"\begin{matrix}x&y\\a&b\end{matrix}"#,
                           #"\mathbf{x}+\mathbb{R}"#, #"\widehat{x}"#, #"\overbrace{x+y+z}^{n}"#, #"\overrightarrow{x+y}"#] {
                do {
                    let svg = try engine.svg(engine.compile(source), options: options)
                    XCTAssertTrue(svg.contains("<svg"), source)
                } catch { XCTFail("\(font.data.count) bytes, \(source): \(error)") }
            }
            let tooWide = "\\widehat{" + String(repeating: "x", count: 40) + "}"
            XCTAssertThrowsError(try engine.svg(engine.compile(tooWide), options: options)) {
                XCTAssertEqual(($0 as? MathOutputError)?.kind, .unsupported)
            }
        }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let fontRoot = root.appendingPathComponent("Sources/RhoeMathOpenTypeResources/Resources")
        let textFiles: [(MathTextFace, String)] = [(.regular, "STIXTwoText-Regular.otf"), (.italic, "STIXTwoText-Italic.otf"),
            (.bold, "STIXTwoText-Bold.otf"), (.boldItalic, "STIXTwoText-BoldItalic.otf")]
        let textFaces = try Dictionary(uniqueKeysWithValues: textFiles.map { (face, filename) in
            (face, try Data(contentsOf: fontRoot.appendingPathComponent(filename)))
        })
        let mixed = try engine.compile(#"\frac{\textbf{mass $x$}}{2}"#)
        for font in fonts {
            var options = MathLayoutOptions(); options.profile = .openTypeMath
            options.fontProvider = SuppliedTestFont(data: font.data, textFaces: textFaces)
            let result = try engine.withLayout(mixed, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            XCTAssertEqual(result.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            XCTAssertTrue(result[0].fonts.contains { $0.postScriptName == "STIXTwoText-Bold" })
            var missing = options; missing.fontProvider = font
            XCTAssertThrowsError(try engine.svg(mixed, options: missing)) {
                XCTAssertEqual(($0 as? MathOutputError)?.kind, .unsupported)
            }
        }
        XCTAssertNotEqual(observations[0].fonts[0].sha256, observations[1].fonts[0].sha256)
        XCTAssertNotEqual(observations[0].fonts[0].postScriptName, observations[1].fonts[0].postScriptName)
        XCTAssertNotEqual(observations[0].data, observations[1].data)
        #else
        throw XCTSkip("Native custom-font owner is not yet available on this test host")
        #endif
    }
}
