import Foundation
import XCTest
@testable import RhoeMathFontData

final class CustomOpenTypeMathFontTests: XCTestCase {
    func testIndependentSuppliedFontIdentitiesAndMathData() throws {
        let environment = ProcessInfo.processInfo.environment
        let paths = [environment["SM075_TEST_MATH_FONT_1"] ?? "/usr/local/texlive/2025/texmf-dist/fonts/opentype/public/lm-math/latinmodern-math.otf",
                     environment["SM075_TEST_MATH_FONT_2"] ?? "/usr/local/texlive/2025/texmf-dist/fonts/opentype/public/libertinus-fonts/LibertinusMath-Regular.otf"]
        guard paths.allSatisfy({ FileManager.default.fileExists(atPath: $0) }) else {
            throw XCTSkip("Two independently supplied OpenType-MATH test fonts are not available")
        }
        let selected = try paths.map { try CustomOpenTypeMathFont(bytes: Data(contentsOf: URL(fileURLWithPath: $0))) }
        XCTAssertNotEqual(selected[0].identity.font.binarySHA256, selected[1].identity.font.binarySHA256)
        XCTAssertNotEqual(selected[0].identity.font.postScriptName, selected[1].identity.font.postScriptName)
        XCTAssertNotEqual(selected[0].identity.mathSHA256, selected[1].identity.mathSHA256)
        XCTAssertNotEqual(try selected[0].data.glyph(for: 0x221a), try selected[1].data.glyph(for: 0x221a))
        XCTAssertNotEqual(try selected[0].data.length(.fractionRuleThickness), try selected[1].data.length(.fractionRuleThickness))
        for item in selected {
            XCTAssertGreaterThan(try item.data.glyph(for: 0x78).rawValue, 0)
            XCTAssertGreaterThan(try item.data.length(.fractionRuleThickness).value, 0)
            XCTAssertEqual(item.data.resource, item.identity.font)
            let inventory = try OpenTypeW25FontInventory(data: item.data, profile: .openTypeW25V5, custom: true)
            XCTAssertFalse(inventory.scalars.isEmpty)
            XCTAssertFalse(inventory.physicalGlyphs.isEmpty)
        }
    }

    func testMalformedAndNonMathFontsAreRejected() throws {
        XCTAssertThrowsError(try CustomOpenTypeMathFont(bytes: Data()))
        XCTAssertThrowsError(try CustomOpenTypeMathFont(bytes: Data(repeating: 0, count: 100)))
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/RhoeMathKaTeXResources/Resources/Fonts/KaTeX_Main-Regular.ttf")
        XCTAssertThrowsError(try CustomOpenTypeMathFont(bytes: Data(contentsOf: url)))
    }
}
