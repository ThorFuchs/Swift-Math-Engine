import Testing
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources

/// Actual pinned bytes with C raw decoding only; no native font or preparation.
@Test func w23RawInventoryAccountsForEverySelectedScalarWithoutWideningOldMaps() throws {
    let identity = try OpenTypeMathResourceIdentity.stixO1()
    let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.stixData()),resource:identity.font,mathSHA256:identity.mathSHA256)
    let inventory = try OpenTypeW23FontInventory(data:data)
    #expect(inventory.stage == "byteDerivedOnlyNotNativePreparation")
    #expect(inventory.logicalMap == (try OpenTypeW23Contract.logicalMapIdentity))
    #expect(inventory.sourceRegistry == (try W23Contract.sourceRegistry))
    #expect(inventory.scalars.map(\.logicalScalar) == OpenTypeW23Contract.logicalScalars.sorted())
    #expect(inventory.missingScalars == inventory.scalars.filter { $0.glyph == nil }.map(\.logicalScalar))
    #expect(Set(inventory.physicalGlyphs).count == inventory.physicalGlyphs.count)
    #expect(inventory.physicalGlyphs.allSatisfy { $0.rawValue > 0 && $0.rawValue < identity.font.glyphCount })
    #expect(inventory.physicalGlyphs.count <= Int(identity.font.glyphCount))
    #expect(inventory.workEntries <= 100_000)
    // Independent FontTools4.60.2 raw inspection of this exact E envelope/font,
    // retained in C22/RawInventory/FONTTOOLS_RAW.json. These are raw data counts,
    // never native/source coverage quotas.
    #expect(inventory.scalars.count == 1113 && inventory.missingScalars.isEmpty)
    #expect(inventory.physicalGlyphs.count == 1315 && inventory.verticalConstructions.count == 45)
    // Minimum structural families must be accounted in the logical inventory,
    // without treating a raw construction as proof of native support.
    for scalar: UInt32 in [0x221A,0x2211,0x220F,0x222B] {
        let record = try #require(inventory.scalars.first { $0.logicalScalar == scalar })
        let glyph = try #require(record.glyph)
        #expect(inventory.verticalConstructions.contains { $0.key.baseGlyph == glyph })
    }
    // Ordinary bar meaning is not overwritten with the automatic physical route.
    for scalar: UInt32 in [0x2223,0x2225] {
        let ordinary = try #require(inventory.scalars.first { $0.logicalScalar == scalar })
        #expect(ordinary.glyph == (try data.glyph(for:scalar)))
        let automatic = try #require(inventory.inheritedAutomaticDelimiters.constructions[scalar])
        #expect(automatic.key.baseGlyph == (try data.glyph(for:OpenTypeMathContract.delimiterConstructionScalar(for:scalar))))
    }
    #expect(OpenTypeMathContract.semanticScalars.count == 69)
    #expect(OpenTypeMathContract.delimiterSemanticScalars.count == 14)
}

@Test func w23RawInventoryRejectsRelabelledPhysicalResourceEvenWithTheSameFontBytes() throws {
    let identity = try OpenTypeMathResourceIdentity.stixO1()
    let foreign = try FontResource(id:.init(rawValue:"C22.unadmitted-STIX-label"),binarySHA256:identity.font.binarySHA256,
        faceIndex:identity.font.faceIndex,postScriptName:identity.font.postScriptName,
        glyphCount:identity.font.glyphCount,unitsPerEm:identity.font.unitsPerEm)
    let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.stixData()),resource:foreign,mathSHA256:identity.mathSHA256)
    #expect(throws:ContractError.invalid("W23 raw inventory requires the exact pinned STIX font/MATH identity")) {
        _ = try OpenTypeW23FontInventory(data:data)
    }
}
