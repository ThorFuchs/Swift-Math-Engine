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
        let id = try OpenTypeMathResourceIdentity.stixO1()
        return try .init(bytes:OpenTypeMathResources.stixData(),resource:id.font,mathSHA256:id.mathSHA256)
    }

    func testSelectedFiniteBatchConservesScalarMeasurementsOnTheSamePhysicalOwner() throws {
        let native = try face(); defer { try? native.close() }
        let inventory = try OpenTypeW23FontInventory(data:native.data)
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
        if let folder = ProcessInfo.processInfo.environment["RHOE_C22_RAW_NATIVE_DIR"] {
            struct Record: Encodable {
                let kind = "Actual C native glyph measurement machinery; source/layout/draw notRun"
                let testedSource: String
                let ownerID: UUID
                let physicalThread: UInt64
                let inventory: OpenTypeW23FontInventory
                let measurements: [OpenTypeGlyphMeasurement]
                let receiptResource: FontResource
                let receiptPoints: DrawingPoints
                let receiptRevision: String
                let scalarControlCount: Int
            }
            let directory = URL(fileURLWithPath:folder,isDirectory:true)
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            let file = directory.appendingPathComponent("C22-actual-native-batch.json")
            guard !FileManager.default.fileExists(atPath:file.path) else {
                throw ContractError.invalid("Preserve prior C22 observations; use a fresh invocation directory")
            }
            let record = Record(testedSource:ProcessInfo.processInfo.environment["RHOE_C22_TESTED_SOURCE"] ?? "notSupplied",
                ownerID:identity,physicalThread:physicalThread,inventory:inventory,measurements:result.measurements,
                receiptResource:result.receipt.resource,receiptPoints:result.receipt.pointSize,
                receiptRevision:result.receipt.providerRevision,scalarControlCount:scalar.count)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys,.prettyPrinted]
            try encoder.encode(record).write(to:file,options:.atomic)
        }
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
