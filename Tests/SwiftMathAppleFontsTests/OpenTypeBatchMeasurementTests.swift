import Foundation
import XCTest
import Darwin
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources
@testable import SwiftMathAppleFonts

/// Native machinery controls only. No original B source, projection, layout,
/// drawing, comparison or native-profile admission follows from these methods.
final class OpenTypeBatchMeasurementTests: XCTestCase {
    private func face() throws -> OpenTypeNativeFace {
        let id = try OpenTypeMathResourceIdentity.w26Dotless(.stixTwo)
        return try .init(bytes:OpenTypeMathResources.stixW26DotlessData(),resource:id.font,mathSHA256:id.mathSHA256)
    }

    func testSelectedFiniteBatchConservesScalarMeasurementsOnTheSamePhysicalOwner() throws {
        let native = try face(); defer { try? native.close() }
        let inventory = try OpenTypeW25FontInventory(data:native.data,profile:.openTypeSharedText)
        var physicalThread: UInt64 = 0
        XCTAssertEqual(pthread_threadid_np(nil,&physicalThread),0)
        XCTAssertEqual(native.creatingPhysicalThread,physicalThread)
        let identity = native.ownerIdentity
        let result = try native.measureBatch(inventory.physicalGlyphs)
        XCTAssertEqual(result.measurements.map(\.glyph),inventory.physicalGlyphs)
        XCTAssertEqual(result.receipt.resource,native.data.resource)
        XCTAssertEqual(result.receipt.pointSize.value,1000)
        XCTAssertEqual(result.receipt.providerRevision,"W23.C.opentype-native-face.batch.v1")
        let scalar = try inventory.physicalGlyphs.map { try native.measure($0) }
        XCTAssertEqual(try InspectionEncoding.encode(result.measurements),try InspectionEncoding.encode(scalar))
        XCTAssertEqual(native.ownerIdentity,identity)
        XCTAssertEqual(native.creatingPhysicalThread,physicalThread)
    }

    func testEmptyDuplicateOversizedAndClosedBatchesRefuseWithoutLeakingAFont() throws {
        let native = try face(); defer { try? native.close() }
        let glyph = try native.data.glyph(for:0x1D465)
        XCTAssertThrowsError(try native.measureBatch([]))
        XCTAssertThrowsError(try native.measureBatch([glyph,glyph]))
        XCTAssertThrowsError(try native.measureBatch(Array(repeating:glyph,count:OpenTypeW23FontInventory.maximumPhysicalGlyphs+1)))
        XCTAssertThrowsError(try native.measureBatch([GlyphID(rawValue:0)]))
        let good = try native.measureBatch([glyph])
        XCTAssertEqual(good.measurements.count,1)
        XCTAssertEqual(try XCTUnwrap(good.measurements.first).glyph,glyph)
        try native.close()
        XCTAssertThrowsError(try native.measureBatch([glyph]))
    }
}
