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

    @Test func newExactEnvelopeAddsOnlyFourSelectedMeaningsAndPreservesOldMappings() throws {
        let data = try data()
        let old = try OpenTypeW23FontInventory(data:data), current = try OpenTypeW24FontInventory(data:data)
        #expect(old.logicalMap == (try OpenTypeW23Contract.logicalMapIdentity))
        #expect(current.logicalMap == (try OpenTypeW24Contract.logicalMapIdentity))
        #expect(current.sourceRegistry == (try W24Contract.sourceRegistry))
        let previous = Set(old.scalars.map(\.logicalScalar)), selected = Set(current.scalars.map(\.logicalScalar))
        #expect(previous.count == 1113 && selected.count == 1117)
        #expect(selected.subtracting(previous) == [0x2A,0x2D,0x2209,0x2260])
        let currentMap = Dictionary(uniqueKeysWithValues:current.scalars.map { ($0.logicalScalar,$0.glyph) })
        for row in old.scalars { #expect(currentMap[row.logicalScalar] == .some(row.glyph)) }
        for scalar in [UInt32(0x2A),0x2D,0x2209,0x2260] {
            let glyph = try data.glyph(for:scalar)
            #expect(currentMap[scalar] == .some(.some(glyph)))
            #expect(current.physicalGlyphs.contains(glyph))
        }
        #expect(!selected.contains(0xE020)) // compatibility overlay PUA is never logical STIX input
        #expect(current.physicalGlyphs.count <= OpenTypeW24FontInventory.maximumPhysicalGlyphs)
        #expect(current.font == old.font && current.mathSHA256 == old.mathSHA256)
    }

    @Test func newReaderDoesNotMutateOrRelabelTheOldByteDerivedRecord() throws {
        let data = try data(), encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let before = try encoder.encode(OpenTypeW23FontInventory(data:data))
        let current = try OpenTypeW24FontInventory(data:data)
        let after = try encoder.encode(OpenTypeW23FontInventory(data:data))
        #expect(before == after)
        #expect(current.stage == "byteDerivedOnlyNotNativePreparation")
        #expect(current.logicalMap != (try OpenTypeW23Contract.logicalMapIdentity))
        #expect(current.sourceRegistry != (try W23Contract.sourceRegistry))
        #expect(current.missingScalars.isEmpty)
    }
}
