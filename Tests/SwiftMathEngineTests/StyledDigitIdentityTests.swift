import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import XCTest
import SwiftMathEngine

private final class GlyphIdentityReader: NSObject, XMLParserDelegate {
    var entries: Set<String> = []
    var positions: [String] = []
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes: [String: String]) {
        guard elementName == "path", let face = attributes["data-font-id"],
              let hash = attributes["data-font-sha256"], let glyph = attributes["data-glyph"] else { return }
        entries.insert(face + "|" + hash + "|" + glyph)
        positions.append(attributes["transform"] ?? "")
    }
}

final class StyledDigitIdentityTests: XCTestCase {
    func testAllDigitsUseTheirPinnedReferenceFacesAndGlyphs() throws {
        let values: [(String,String,String,Int)] = [
            ("mathit", "Main-Italic", "0d85ae7cc30f23790a7f1a58c4a112fdca8aae769b6ba11429af1d98b1b6cb3a", 18),
            ("mathsfit", "SansSerif-Italic", "3931dd81faed86ba021bb2bbdc36f5bed9a38d6b4f4077aca59b265aa1b02083", 19),
            ("mathfrak", "Fraktur-Regular", "1e6f9579e90e2cac37f8f60a597c436e075c114385652b7cbeb0dec0421291b3", 16),
            ("frak", "Fraktur-Regular", "1e6f9579e90e2cac37f8f60a597c436e075c114385652b7cbeb0dec0421291b3", 16)
        ]
        let engine = MathEngine()
        for (command, face, hash, first) in values {
            for prefix in ["", #"\text{a}+"#] {
                let source = prefix + "\\" + command + "{0123456789}"
                let expression = try engine.compile(source)
                for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                    var options = MathLayoutOptions(); options.profile = profile
                    let svg = try engine.svg(expression, options: options)
                    let reader = GlyphIdentityReader(), parser = XMLParser(data: Data(svg.utf8))
                    parser.delegate = reader
                    XCTAssertTrue(parser.parse(), source)
                    for digit in 0...9 {
                        XCTAssertTrue(reader.entries.contains("katex-0.19.0/" + face + "|" + hash + "|" + String(first + digit)), "\(source) / \(profile) / \(digit)")
                    }
                }
            }
        }
    }
    func testUnrelatedUnsupportedStyleDoesNotFallBackInMixedText() throws {
        let engine = MathEngine()
        let expression = try engine.compile(#"\text{a}+\boldsymbol{+}"#)
        var options = MathLayoutOptions(); options.profile = .openTypeMath
        XCTAssertThrowsError(try engine.svg(expression, options: options)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind.rawValue, MathOutputError.Kind.unsupported.rawValue)
        }
    }

    func testDisplayModeAndNestedScriptSizes() throws {
        let engine = MathEngine()
        var compile = MathCompileOptions(); compile.mode = .display
        let expression = try engine.compile(#"\mathit{0123}_{\mathfrak{456}}^{\mathsfit{789}}"#, options: compile)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let svg = try engine.svg(expression, options: options)
            XCTAssertTrue(svg.contains("katex-0.19.0/Main-Italic"))
            XCTAssertTrue(svg.contains("katex-0.19.0/Fraktur-Regular"))
            XCTAssertTrue(svg.contains("katex-0.19.0/SansSerif-Italic"))
        }
    }

    func testAdjacentItalicDigitsUseReferenceFamilySpacing() throws {
        let engine = MathEngine()
        for source in [#"\mathit{0}"#, #"\mathit{01}"#, #"\mathit{0123456789}"#] {
            let expression = try engine.compile(source)
            var katex = MathLayoutOptions(); katex.profile = .kaTeXCompatible
            var openType = MathLayoutOptions(); openType.profile = .openTypeMath
            let expected = try engine.withLayout(expression, options: katex, outputs: [.svg]) { $0[0] }
            let actual = try engine.withLayout(expression, options: openType, outputs: [.svg]) { $0[0] }
            XCTAssertEqual(actual.width, expected.width, accuracy: 0.00001, source)
        }
    }

    func testItalicDigitCorrectionRespectsFollowingFontFamily() throws {
        let engine = MathEngine()
        var options = MathLayoutOptions(); options.profile = .openTypeMath
        func positions(_ source: String) throws -> [String] {
            let svg = try engine.svg(engine.compile(source), options: options)
            let reader = GlyphIdentityReader(), parser = XMLParser(data: Data(svg.utf8))
            parser.delegate = reader
            XCTAssertTrue(parser.parse(), source)
            return reader.positions
        }
        let digits = try positions(#"\mathit{01}"#)
        let sameFamily = try positions(#"\mathit{0x}"#)
        let differentFamily = try positions(#"\mathit{0}\mathbf{x}"#)
        XCTAssertEqual(digits.count, 2)
        XCTAssertEqual(sameFamily.count, 2)
        XCTAssertEqual(differentFamily.count, 2)
        guard digits.count == 2, sameFamily.count == 2, differentFamily.count == 2 else { return }
        XCTAssertEqual(digits[1], sameFamily[1])
        XCTAssertNotEqual(digits[1], differentFamily[1])
    }

}
