import Foundation
import Testing
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources

/// Real pinned bytes through C's decoder, not native font preparation/source calls.
struct OpenTypeW24InventoryTests {
    private func data() throws -> OpenTypeFontData {
        let identity = try OpenTypeMathResourceIdentity.stixW24()
        return try .init(bytes:Array(OpenTypeMathResources.stixW24Data()),resource:identity.font,mathSHA256:identity.mathSHA256)
    }

    @Test func everydayEnvelopeAddsOnlyFourSelectedMeaningsToTheW23Scalars() throws {
        let data = try data()
        let current = try OpenTypeW24FontInventory(data:data)
        #expect(current.stage == "byteDerivedOnlyNotNativePreparation")
        #expect(current.logicalMap == (try OpenTypeW24Contract.logicalMapIdentity))
        #expect(current.sourceRegistry == (try W24Contract.sourceRegistry))
        let selected = Set(current.scalars.map(\.logicalScalar))
        #expect(OpenTypeW23Contract.logicalScalars.count == 1113 && selected.count == 1117 + SymbolAtomContract.katexExtensionScalars.count)
        #expect(selected.subtracting(OpenTypeW23Contract.logicalScalars).subtracting(SymbolAtomContract.katexExtensionScalars) == [0x2A,0x2D,0x2209,0x2260])
        let currentMap = Dictionary(uniqueKeysWithValues:current.scalars.map { ($0.logicalScalar,$0.glyph) })
        for scalar in [UInt32(0x2A),0x2D,0x2209,0x2260] {
            let glyph = try data.glyph(for:scalar)
            #expect(currentMap[scalar] == .some(.some(glyph)))
            #expect(current.physicalGlyphs.contains(glyph))
        }
        #expect(!selected.contains(0xE020)) // compatibility overlay PUA is never logical STIX input
        #expect(current.physicalGlyphs.count <= OpenTypeW24FontInventory.maximumPhysicalGlyphs)
        #expect(current.font == data.resource && current.mathSHA256 == data.mathSHA256)
        #expect(current.missingScalars.isEmpty)
    }
}
