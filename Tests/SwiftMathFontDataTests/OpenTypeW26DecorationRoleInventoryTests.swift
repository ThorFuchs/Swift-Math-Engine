import Foundation
import XCTest
import SwiftMathModel
import SwiftMathOpenTypeResources
@testable import SwiftMathFontData

final class OpenTypeW26DecorationRoleInventoryTests: XCTestCase {
    private func data() throws -> OpenTypeFontData {
        let identity = try OpenTypeW26DecorationContract.resources
        return try .init(bytes:Array(OpenTypeMathResources.stixW26DecorationsData()),resource:identity.font,mathSHA256:identity.mathSHA256)
    }

    func testAll15ExactRolesHave61ActualGlyphsAndShortOriginalVariants() throws {
        let raw = try data()
        let roles = try OpenTypeDecorationRoleInventory(data:raw,rolesData:OpenTypeMathResources.w26DecorationRolesData())
        XCTAssertEqual(roles.constructions.count,15); XCTAssertEqual(roles.physicalGlyphs.count,61)
        for (kind,construction) in roles.constructions {
            let scalar = try XCTUnwrap(OpenTypeW26DecorationContract.decorationScalars[kind])
            let glyph = try raw.glyph(for:scalar)
            XCTAssertEqual(construction.key.baseGlyph,glyph)
            let plan = try OpenTypeStretchPlanner.planHorizontal(construction:construction,target:.init(200))
            XCTAssertEqual(plan.kind,.variant)
            XCTAssertTrue(plan.glyphs.allSatisfy { roles.physicalGlyphs.contains($0.glyph) })
        }
    }

    func testOriginalGroupCeilingsAndFourBadRightJointsStayRequestLocal() throws {
        let roles = try OpenTypeDecorationRoleInventory(data:data(),rolesData:OpenTypeMathResources.w26DecorationRolesData())
        for (kind,construction) in roles.constructions {
            do {
                let plan = try OpenTypeStretchPlanner.planHorizontal(construction:construction,target:.init(4000))
                XCTAssertFalse([DecorationKind.overgroup,.undergroup,.overrightarrow,.underrightarrow,.overleftrightarrow,.underleftrightarrow].contains(kind))
                XCTAssertEqual(plan.kind,.assembly)
                XCTAssertGreaterThanOrEqual(plan.extent.value,4000)
                XCTAssertLessThanOrEqual(plan.glyphs.count,OpenTypeStretchLimits.maximumParts)
            } catch {
                if [DecorationKind.overgroup,.undergroup].contains(kind) {
                    XCTAssertEqual(error as? OpenTypeStretchFailure,.insufficientConstruction)
                } else {
                    XCTAssertTrue([DecorationKind.overrightarrow,.underrightarrow,.overleftrightarrow,.underleftrightarrow].contains(kind))
                    XCTAssertEqual(error as? OpenTypeStretchFailure,.invalidConstruction("active joint below minimum overlap"))
                }
            }
            XCTAssertEqual(try OpenTypeStretchPlanner.planHorizontal(construction:construction,target:.init(200)).kind,.variant)
        }
    }

    func testTamperedOrWrongRoleResourceRefusesAndExactDecodeStillWorks() throws {
        let raw = try data(), bytes = try OpenTypeMathResources.w26DecorationRolesData()
        var changed = bytes; changed[changed.startIndex] ^= 1
        XCTAssertThrowsError(try OpenTypeDecorationRoleInventory(data:raw,rolesData:changed))
        XCTAssertThrowsError(try OpenTypeDecorationRoleInventory(data:raw,rolesData:OpenTypeMathResources.w26AccentRolesData()))
        XCTAssertEqual(try OpenTypeDecorationRoleInventory(data:raw,rolesData:bytes).physicalGlyphs.count,61)
    }
}
