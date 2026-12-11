import Testing
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources

/// Real raw bytes/finite map proof, not native measurement or glyph admission.
struct OpenTypeW25FontInventoryTests {
    private func fixture() throws -> (OpenTypeFontData,OpenTypeW25FontInventory) {
        let identity = try OpenTypeW26DotlessContract.resources
        let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.stixW26DotlessData()),
            resource:identity.font,mathSHA256:identity.mathSHA256)
        return (data,try .init(data:data,profile:.openTypeW25V5))
    }

    @Test func exactNewMapPreservesOldScalarAndPhysicalCoverage() throws {
        let (data,inventory) = try fixture()
        let old = try OpenTypeW24FontInventory(data:data)
        #expect(inventory.logicalMap == (try OpenTypeW26DotlessContract.logicalMapIdentity))
        #expect(inventory.sourceRegistry == old.sourceRegistry)
        #expect(inventory.font == data.resource && inventory.mathSHA256 == data.mathSHA256)
        #expect(inventory.scalars.count == 1130 + SymbolAtomContract.katexExtensionScalars.count)
        #expect(Set(inventory.scalars.map(\.logicalScalar)) == OpenTypeW26DotlessContract.logicalScalars)
        let values = Dictionary(uniqueKeysWithValues:inventory.scalars.map { ($0.logicalScalar,$0) })
        for record in old.scalars { #expect(values[record.logicalScalar]?.glyph == record.glyph) }
        #expect(Set(old.physicalGlyphs).isSubset(of:Set(inventory.physicalGlyphs)))
        #expect(inventory.physicalGlyphs.count <= OpenTypeW23FontInventory.maximumPhysicalGlyphs)
        #expect(inventory.workEntries <= 100_000)
    }

    @Test func everyAccentHasActualOptionalGlyphAttachmentAndHorizontalMembership() throws {
        let (data,inventory) = try fixture()
        #expect(inventory.accents.map(\.logicalScalar) == OpenTypeW25Contract.accentScalars.sorted())
        for record in inventory.accents {
            guard let glyph = record.glyph else {
                #expect(inventory.missingScalars.contains(record.logicalScalar))
                #expect(record.topAttachment == nil && !record.hasHorizontalConstruction)
                continue
            }
            #expect(glyph == (try data.glyph(for:record.logicalScalar)))
            #expect(record.topAttachment == (try data.topAccentAttachment(of:glyph)))
            let actual = try data.construction(of:glyph,direction:.horizontal)
            #expect(record.hasHorizontalConstruction == (actual != nil))
            if let actual {
                let selected = try #require(inventory.horizontalConstructions.first { $0.key == actual.key })
                #expect(selected.key.font == data.resource && selected.key.mathSHA256 == data.mathSHA256)
                let expected = Set([actual.key.baseGlyph]+actual.variants.map(\.glyph)+(actual.assembly?.parts.map(\.glyph) ?? []))
                #expect(expected.isSubset(of:Set(inventory.physicalGlyphs)))
            }
        }
    }

    @Test func missingLogicalEntriesStayAbsentAndPhysicalIDsStayDeterministic() throws {
        let (_,inventory) = try fixture()
        #expect(inventory.missingScalars == inventory.scalars.filter { $0.glyph == nil }.map(\.logicalScalar))
        #expect(inventory.physicalGlyphs == inventory.physicalGlyphs.sorted { $0.rawValue < $1.rawValue })
        #expect(Set(inventory.physicalGlyphs).count == inventory.physicalGlyphs.count)
        #expect(inventory.physicalGlyphs.allSatisfy { $0.rawValue > 0 && $0.rawValue < inventory.font.glyphCount })
    }
}
