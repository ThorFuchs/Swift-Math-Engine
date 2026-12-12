import XCTest
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources

/// Raw-font inspection assertions; never selected/native feature execution.
final class OpenTypeW26GSUBAccentInventoryTests: XCTestCase {
    func testActualMathDefaultMappingsKeepPhysicalOnlySubstitutesAndDistinctAttachmentAbsence() throws {
        let bytes = Array(try OpenTypeMathResources.mathData(.stixTwo))
        let selected = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let data = try OpenTypeFontData(bytes:bytes,resource:selected.font,mathSHA256:selected.mathSHA256)
        let inventory = try OpenTypeGSUBAccentInventory(bytes:bytes)
        XCTAssertEqual(inventory.gsubSHA256.hex,"2692052a2b2dd66ef649980eb90ef500adca39d91eabdf7617d2f915a3dcd567")
        let dtls = try XCTUnwrap(inventory.lookups.first { $0.feature == .dtls })
        let flac = try XCTUnwrap(inventory.lookups.first { $0.feature == .flac })
        XCTAssertEqual(dtls.featureIndex,25); XCTAssertEqual(dtls.lookupIndex,6); XCTAssertEqual(dtls.pairs.count,30)
        XCTAssertEqual(flac.featureIndex,26); XCTAssertEqual(flac.lookupIndex,30); XCTAssertEqual(flac.pairs.count,10)
        XCTAssertFalse(dtls.requiredInMathDefault || flac.requiredInMathDefault)
        let i = try data.glyph(for:0x69)
        let pair = try XCTUnwrap(dtls.pairs.first { $0.source.id == i })
        XCTAssertNotEqual(pair.source.id,pair.substitute.id)
        XCTAssertEqual(pair.source.advance,pair.substitute.advance)
        XCTAssertNotNil(pair.source.topAccentAttachment)
        XCTAssertNil(pair.substitute.topAccentAttachment) // absence is not source attachment or present zero
        XCTAssertEqual(try data.advance(of:pair.substitute.id),pair.substitute.advance)
        XCTAssertTrue(inventory.font.features.isEmpty)
    }

    func testFlattenedHatMustNotReplaceConstructionLookupBeforeWidthSelection() throws {
        let bytes = Array(try OpenTypeMathResources.mathData(.stixTwo))
        let selected = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let data = try OpenTypeFontData(bytes:bytes,resource:selected.font,mathSHA256:selected.mathSHA256)
        let inventory = try OpenTypeGSUBAccentInventory(bytes:bytes)
        let lookup = try XCTUnwrap(inventory.lookups.first { $0.feature == .flac })
        let hat = try data.glyph(for:0x302)
        let pair = try XCTUnwrap(lookup.pairs.first { $0.source.id == hat })
        let candidate = try data.construction(of:hat,direction:.horizontal)
        let construction = try XCTUnwrap(candidate)
        XCTAssertEqual(construction.variants.count,6)
        XCTAssertEqual(construction.variants.first?.glyph,hat)
        XCTAssertNil(try data.construction(of:pair.substitute.id,direction:.horizontal))
        let covered = Set(lookup.pairs.map { $0.source.id })
        XCTAssertTrue(construction.variants.dropFirst().allSatisfy { !covered.contains($0.glyph) })
        XCTAssertEqual(try data.length(.flattenedAccentBaseHeight).value,656)
    }

    func testForeignTruncatedAndEntryExhaustedInputsRefuseWithoutChangingNextInventory() throws {
        let bytes = Array(try OpenTypeMathResources.mathData(.stixTwo))
        XCTAssertThrowsError(try OpenTypeGSUBAccentInventory(bytes:Array(bytes.prefix(50))))
        var changed = bytes; changed[changed.count-1] ^= 1
        XCTAssertThrowsError(try OpenTypeGSUBAccentInventory(bytes:changed))
        XCTAssertThrowsError(try OpenTypeGSUBAccentInventory(bytes:bytes,limits:.init(entries:1)))
        XCTAssertEqual(try OpenTypeGSUBAccentInventory(bytes:bytes).lookups.count,2)
    }
}
