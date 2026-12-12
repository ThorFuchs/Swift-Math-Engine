import Foundation
import XCTest
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import SwiftMathModel
import SwiftMathKaTeXResources
import SwiftMathOpenTypeResources
@testable import SwiftMathFontData

final class FontConservationWitnessTests: XCTestCase {
    func testIndependentFontConservationObservations() throws {
        func hex(_ data: Data) -> String { SHA256.hash(data: data).map { String(format:"%02x", $0) }.joined() }
        #if os(Linux)
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let katexURL = root.appendingPathComponent("Sources/SwiftMathKaTeXResources/Resources/Fonts/KaTeX_Main-Regular.ttf")
        #else
        let katexURL = try XCTUnwrap(KaTeXFontAssets.fontURL(fileName:"KaTeX_Main-Regular.ttf"))
        #endif
        let katex = try Data(contentsOf:katexURL)
        let katexSFNT = try SFNTIdentity(bytes:Array(katex))
        let metric = try XCTUnwrap(KaTeXMetrics.character(49,face:.main))
        let bytes = Array(try OpenTypeMathResources.mathData(.stixTwo))
        let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let data = try OpenTypeFontData(bytes:bytes,resource:identity.font,mathSHA256:identity.mathSHA256)
        let sfnt = try OpenTypeSFNT(bytes:bytes)
        let gsub = try sfnt.table("GSUB")
        let accentData = try OpenTypeMathResources.accentRolesData(.stixTwo)
        let accents = try OpenTypeAccentRoleInventory(data:data,gsubTable:gsub,rolesData:accentData)
        let decorationData = try OpenTypeMathResources.decorationRolesData(.stixTwo)
        let decorationIdentity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let decorationFont = try OpenTypeFontData(bytes:bytes,resource:decorationIdentity.font,mathSHA256:decorationIdentity.mathSHA256)
        let decorations = try OpenTypeDecorationRoleInventory(data:decorationFont,rolesData:decorationData)
        let glyph = try data.glyph(for:40)
        let construction = try XCTUnwrap(data.construction(of:glyph,direction:.vertical))
        let mathGlyph = try data.glyph(for:0x1d434)
        var badFont = bytes; badFont[badFont.count-1] ^= 1
        var fontRejected = false
        do { _ = try OpenTypeFontData(bytes:badFont,resource:identity.font,mathSHA256:identity.mathSHA256) } catch { fontRejected = true }
        var badRoles = accentData; badRoles[badRoles.startIndex] ^= 1
        var rolesRejected = false
        do { _ = try OpenTypeAccentRoleInventory(data:data,gsubTable:gsub,rolesData:badRoles) } catch { rolesRejected = true }
        XCTAssertTrue(fontRejected); XCTAssertTrue(rolesRejected)
        let observation: [String:Any] = [
            "katexSHA256":hex(katex),"katexUnits":katexSFNT.unitsPerEm,"katexGlyphs":katexSFNT.glyphCount,
            "katexDigitHeight":metric.height,"katexDigitAdvance":metric.advance,
            "stixSHA256":hex(Data(bytes)),"mathSHA256":identity.mathSHA256.hex,"gsubSHA256":hex(Data(gsub)),
            "accentRolesSHA256":hex(accentData),"decorationRolesSHA256":hex(decorationData),
            "accentGlyphCount":accents.physicalGlyphs.count,"decorationGlyphCount":decorations.physicalGlyphs.count,
            "decorationConstructions":decorations.constructions.count,"parenthesisGlyph":glyph.rawValue,
            "variantCount":construction.variants.count,"lastVariantAdvance":construction.variants.last!.advance.value,
            "assemblyParts":construction.assembly?.parts.count ?? 0,"mathGlyph":mathGlyph.rawValue,
            "mathAdvance":try data.advance(of:mathGlyph).value,"changedFontRejected":fontRejected,"changedRolesRejected":rolesRejected
        ]
        let json = try JSONSerialization.data(withJSONObject:observation,options:[.sortedKeys])
        print("SM0231_FONT_ORACLE " + String(decoding:json,as:UTF8.self))
    }
}
