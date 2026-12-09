import Foundation
import CoreText
import CryptoKit
import Darwin
import SwiftMathModel
import SwiftMathNativeContracts
import SwiftMathContractFixtures
import SwiftMathKaTeXResources

/// Test-only Main-Regular font handle owner. No registration, fallback, resolver,
/// production preparation or layout. Confined to its creating thread and lifetime.
package final class PinnedKaTeXFontFixture: NativeFontAccess {
    package let closure: FontClosure
    private let owner: pthread_t
    private var graphicsFont: CGFont?
    private var active = false

    package init() throws {
        closure = try ContractFixtures.drawingResources()
        owner = pthread_self()
        guard let url = KaTeXFontAssets.fontURL(fileName: "KaTeX_Main-Regular.ttf") else {
            throw ContractError.invalid("Missing pinned native fixture font")
        }
        let data = try Data(contentsOf: url)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let expected = closure.fonts[0]
        guard digest == expected.binarySHA256.hex, data.count == 53_580,
              expected.faceIndex == 0, expected.variations.isEmpty, expected.features.isEmpty,
              let provider = CGDataProvider(data: data as CFData), let font = CGFont(provider),
              font.postScriptName as String? == expected.postScriptName,
              font.numberOfGlyphs == expected.glyphCount, font.unitsPerEm == expected.unitsPerEm else {
            throw ContractError.invalid("Pinned fixture bytes/CGFont identity mismatch")
        }
        graphicsFont = font
    }
    package func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
                                 body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        try checkContext()
        guard !active, let graphicsFont, id == closure.fonts[0].id, pointSize.value > 0 else {
            throw ContractError.invalid("Closed/reentrant/unknown fixture font or invalid size")
        }
        active = true
        defer { active = false }
        let font = CTFontCreateWithGraphicsFont(graphicsFont, pointSize.value, nil, nil)
        let expected = closure.fonts[0]
        guard CTFontCopyPostScriptName(font) as String == expected.postScriptName,
              CTFontGetGlyphCount(font) == expected.glyphCount,
              CTFontGetUnitsPerEm(font) == expected.unitsPerEm,
              (CTFontCopyVariation(font).map { CFDictionaryGetCount($0) } ?? 0) == 0 else {
            throw ContractError.invalid("Actual native fixture font identity mismatch")
        }
        let receipt = try FontUseReceipt(requested: expected, actual: expected,
            requestedSize: pointSize, actualSize: DrawingPoints(CTFontGetSize(font)),
            providerRevision: "W01.native-font-fixture.v1")
        try body(font)
        return receipt
    }
    package func close() throws {
        try checkContext()
        guard !active else { throw ContractError.invalid("Cannot close a font during its callback") }
        graphicsFont = nil // No global registrations were created; no unrelated font can be removed.
    }
    private func checkContext() throws {
        guard pthread_equal(owner, pthread_self()) != 0 else {
            throw ContractError.invalid("Native font fixture used outside its creating thread")
        }
    }
}
