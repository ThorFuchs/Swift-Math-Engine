import Foundation
import XCTest
import Darwin
import SwiftMathModel
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources

/// Actual native owner controls when executed. Source projection, layout,
/// drawing, comparison and benchmark stages remain separate.
final class OpenTypeW23PreparationTests: XCTestCase {
    func testCommonOwnerPreparesOnlyTheExactFiniteByteDerivedClosure() throws {
        let owner = try OpenTypeFontProvider(data:OpenTypeMathResources.stixW23Data(),identity:.stixW23(),
            profile:.openTypeW23,maximumRequests:4)
        defer { try? owner.close() }
        var thread: UInt64 = 0
        XCTAssertEqual(pthread_threadid_np(nil,&thread),0)
        XCTAssertEqual(owner.creatingPhysicalThread,thread)
        XCTAssertEqual(owner.providerRevision,"W23.C.opentype-provider.common.v1")
        XCTAssertEqual(owner.metrics.metricsRevision,OpenTypeW23Contract.metricsRevision)
        XCTAssertEqual(owner.metrics.layoutPolicy,OpenTypeW23Contract.layoutPolicy)
        XCTAssertEqual(owner.closure.stage,.observed)
        XCTAssertEqual(owner.closure.resolution,.openTypeMath(try .stixW23()))
        XCTAssertNil(owner.metrics.constructionInventory)
        let inventory = try XCTUnwrap(owner.metrics.commonInventory)
        XCTAssertEqual(inventory.logicalMap,try OpenTypeW23Contract.logicalMapIdentity)
        XCTAssertEqual(Set(inventory.scalars.map(\.logicalScalar)),OpenTypeW23Contract.logicalScalars)
        XCTAssertEqual(owner.metrics.preparedPhysicalGlyphs,inventory.physicalGlyphs)
        XCTAssertLessThanOrEqual(inventory.physicalGlyphs.count,4096)
        for row in inventory.scalars {
            if let glyph = row.glyph {
                XCTAssertEqual(try owner.metrics.glyph(for:row.logicalScalar).glyph,glyph)
            } else {
                XCTAssertThrowsError(try owner.metrics.glyph(for:row.logicalScalar))
            }
        }
        for c in inventory.verticalConstructions {
            for id in [c.key.baseGlyph] + c.variants.map(\.glyph) + (c.assembly?.parts.map(\.glyph) ?? []) {
                XCTAssertEqual(try owner.metrics.glyph(id,in:c.key).glyph,id)
            }
        }
        let sqrt = try owner.metrics.verticalConstruction(for:0x221A)
        XCTAssertEqual(sqrt.key.baseGlyph,try owner.metrics.glyph(for:0x221A).glyph)
        let rootMembers = Set([sqrt.key.baseGlyph] + sqrt.variants.map(\.glyph) + (sqrt.assembly?.parts.map(\.glyph) ?? []))
        let unrelated = try XCTUnwrap(inventory.physicalGlyphs.first { !rootMembers.contains($0) })
        XCTAssertThrowsError(try owner.metrics.glyph(unrelated,in:sqrt.key))
        XCTAssertThrowsError(try owner.metrics.glyph(for:0xE000))
        // Automatic fence routing and ordinary logical bars have distinct GIDs.
        XCTAssertNotEqual(try owner.metrics.construction(for:0x2223).key.baseGlyph,
            try owner.metrics.glyph(for:0x2223).glyph)
        XCTAssertEqual(owner.creatingPhysicalThread,thread)
    }

    func testCommonResourceCannotMasqueradeAsAHistoricalProfileOrConversely() throws {
        let bytes = try OpenTypeMathResources.stixW23Data()
        for profile in [LayoutProfile.openTypeO1,.openTypeO1V2,.openTypeO2,.openTypeO3] {
            XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixW23(),profile:profile))
        }
        XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixO1(),profile:.openTypeW23))
        XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixO3(),profile:.openTypeW23))
        XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixW23(),profile:.openTypeW23,maximumRequests:0))
        XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixW23(),profile:.openTypeW23,maximumRequests:16_385))
    }
}
