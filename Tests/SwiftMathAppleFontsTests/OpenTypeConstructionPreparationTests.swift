import Foundation
import XCTest
import Darwin
import SwiftMathModel
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathOpenTypeResources

final class OpenTypeConstructionPreparationTests: XCTestCase {
    func testO3PreparesExactByteDerivedPhysicalClosureOnSameCreatingThread() throws {
        let owner = try OpenTypeFontProvider(data:OpenTypeMathResources.stixO3Data(),identity:.stixO3(),profile:.openTypeO3)
        defer { try? owner.close() }
        var physicalThread: UInt64 = 0
        XCTAssertEqual(pthread_threadid_np(nil,&physicalThread),0)
        XCTAssertEqual(owner.creatingPhysicalThread,physicalThread)
        XCTAssertEqual(owner.profile,.openTypeO3)
        XCTAssertEqual(owner.providerRevision,"W19.C.opentype-provider.v3")
        let inventory = try XCTUnwrap(owner.metrics.constructionInventory)
        XCTAssertEqual(Set(inventory.constructions.keys),OpenTypeMathContract.delimiterSemanticScalars)
        XCTAssertEqual(inventory.glyphs.count,177)
        var expected = Set(inventory.glyphs)
        for scalar in OpenTypeMathContract.semanticScalars { expected.insert(try owner.metrics.glyph(for:scalar).glyph) }
        XCTAssertEqual(Set(owner.metrics.preparedPhysicalGlyphs),expected)
        XCTAssertEqual(expected.count,246)
        var values: [SwiftMathModel.GlyphID:OpenTypeGlyphMeasurement] = [:]
        for c in inventory.constructions.values {
            let ids = [c.key.baseGlyph] + c.variants.map(\.glyph) + (c.assembly?.parts.map(\.glyph) ?? [])
            for id in ids {
                let measurement = try owner.metrics.glyph(id,in:c.key)
                XCTAssertEqual(measurement.glyph,id)
                XCTAssertEqual(measurement.advance,try owner.metrics.data.advance(of:id))
                XCTAssertGreaterThan(measurement.inkHeight.value,0)
                values[id] = measurement
            }
        }
        XCTAssertEqual(values.count,177)
        let paren = try owner.metrics.construction(for:40)
        XCTAssertThrowsError(try owner.metrics.glyph(GlyphID(rawValue:3300),in:paren.key))
        XCTAssertThrowsError(try owner.metrics.glyph(GlyphID(rawValue:6759),in:paren.key))
        XCTAssertThrowsError(try owner.metrics.construction(for:0x7c)) // logical bars remain2223/2225
        XCTAssertEqual(try owner.metrics.construction(for:0x2223).key.baseGlyph.rawValue,1062)
        XCTAssertEqual(try owner.metrics.construction(for:0x2225).key.baseGlyph.rawValue,1063)
        XCTAssertEqual(owner.creatingPhysicalThread,physicalThread)
        if let folder = ProcessInfo.processInfo.environment["RHOE_C18_EVIDENCE_DIR"] {
            struct Snapshot: Encodable {
                let kind = "Actual C package native preparation; source/layout/Core/drawing notRun in this file"
                let profile: LayoutProfile
                let resources: FontClosure
                let providerRevision: String
                let owner: UUID
                let creatingPhysicalThread: UInt64
                let inventory: OpenTypeConstructionInventory
                let allPreparedPhysicalGlyphs: [SwiftMathModel.GlyphID]
                let nativeConstructionMeasurements: [OpenTypeGlyphMeasurement]
            }
            let snapshot = Snapshot(profile:owner.profile,resources:owner.closure,providerRevision:owner.providerRevision,
                owner:owner.metrics.ownerIdentity,creatingPhysicalThread:physicalThread,inventory:inventory,
                allPreparedPhysicalGlyphs:owner.metrics.preparedPhysicalGlyphs,
                nativeConstructionMeasurements:values.values.sorted { $0.glyph.rawValue < $1.glyph.rawValue })
            let url = URL(fileURLWithPath:folder,isDirectory:true)
            try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys,.prettyPrinted]
            let file = url.appendingPathComponent("actual-o3-native-preparation.json")
            guard !FileManager.default.fileExists(atPath:file.path) else { throw ContractError.invalid("Preserve earlier native observations; use a fresh invocation directory") }
            try encoder.encode(snapshot).write(to:file,options:.atomic)
        }
    }

    func testO3ResourceCannotCrossOldProfilesAndOldPreparationStaysSemantic69Only() throws {
        let bytes = try OpenTypeMathResources.stixData()
        XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixO1(),profile:.openTypeO3))
        for profile in [LayoutProfile.openTypeO1,.openTypeO1V2,.openTypeO2] {
            XCTAssertThrowsError(try OpenTypeFontProvider(data:bytes,identity:.stixO3(),profile:profile))
            let old = try OpenTypeFontProvider(data:bytes,identity:.stixO1(),profile:profile)
            defer { try? old.close() }
            XCTAssertNil(old.metrics.constructionInventory)
            XCTAssertEqual(old.metrics.preparedPhysicalGlyphs.count,69)
            XCTAssertThrowsError(try old.metrics.construction(for:40))
            XCTAssertEqual(old.providerRevision,profile == .openTypeO1 ? OpenTypeFontProvider.revision : "W18.C.opentype-provider.v2")
        }
    }
}
