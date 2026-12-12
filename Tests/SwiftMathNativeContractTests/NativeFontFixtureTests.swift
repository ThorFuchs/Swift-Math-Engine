import Testing
import CoreText
import SwiftMathModel
import SwiftMathNativeContractFixtures

@Test func exactPinnedFontLoadsWithoutRegistrationAndRejectsInvalidUse() throws {
    let provider = try PinnedKaTeXFontFixture()
    let resource = provider.closure.fonts[0]
    var calls = 0
    let receipt = try provider.withVerifiedFont(resource.id, pointSize: DrawingPoints(20)) { font in
        calls += 1
        #expect(CTFontCopyPostScriptName(font) as String == "KaTeX_Main-Regular")
        var chars: [UniChar] = [49, 50]
        var glyphs: [CGGlyph] = [0, 0]
        #expect(CTFontGetGlyphsForCharacters(font, &chars, &glyphs, 2))
        #expect(glyphs == [20, 21])
        #expect(CTFontCreatePathForGlyph(font, glyphs[0], nil) != nil)
        #expect(throws: ContractError.self) { try provider.close() }
    }
    #expect(calls == 1)
    #expect(receipt.resource == resource)
    #expect(throws: ContractError.self) {
        try provider.withVerifiedFont(.init(rawValue: "unknown"), pointSize: DrawingPoints(20)) { _ in Issue.record("Unknown font callback ran") }
    }
    try provider.close()
    #expect(throws: ContractError.self) {
        try provider.withVerifiedFont(resource.id, pointSize: DrawingPoints(20)) { _ in Issue.record("Closed callback ran") }
    }
}
