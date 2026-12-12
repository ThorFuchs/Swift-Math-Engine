import Foundation
import XCTest
import SwiftMathModel
import SwiftMathOpenTypeResources
@testable import SwiftMathFontData

final class OpenTypeW26DecorationRoleInventoryTests: XCTestCase {
    private func data() throws -> OpenTypeFontData {
        let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        return try .init(bytes:Array(OpenTypeMathResources.mathData(.stixTwo)),resource:identity.font,mathSHA256:identity.mathSHA256)
    }

    func testAll15ExactRolesHave61ActualGlyphsAndShortOriginalVariants() throws {
        let raw = try data()
        let roles = try OpenTypeDecorationRoleInventory(data:raw,rolesData:OpenTypeMathResources.decorationRolesData(.stixTwo))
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
        let roles = try OpenTypeDecorationRoleInventory(data:data(),rolesData:OpenTypeMathResources.decorationRolesData(.stixTwo))
        for (kind,construction) in roles.constructions {
            do {
                let plan = try OpenTypeStretchPlanner.planHorizontal(construction:construction,target:.init(4000))
                XCTAssertFalse([DecorationKind.overgroup,.undergroup].contains(kind))
                XCTAssertEqual(plan.kind,.assembly)
                XCTAssertGreaterThanOrEqual(plan.extent.value,4000)
                XCTAssertLessThanOrEqual(plan.glyphs.count,OpenTypeStretchLimits.maximumParts)
            } catch {
                XCTAssertTrue([DecorationKind.overgroup,.undergroup].contains(kind))
                XCTAssertEqual(error as? OpenTypeStretchFailure,.insufficientConstruction)
            }
            XCTAssertEqual(try OpenTypeStretchPlanner.planHorizontal(construction:construction,target:.init(200)).kind,.variant)
        }
    }

    func testTamperedOrWrongRoleResourceRefusesAndExactDecodeStillWorks() throws {
        let raw = try data(), bytes = try OpenTypeMathResources.decorationRolesData(.stixTwo)
        var changed = bytes; changed[changed.startIndex] ^= 1
        XCTAssertThrowsError(try OpenTypeDecorationRoleInventory(data:raw,rolesData:changed))
        XCTAssertThrowsError(try OpenTypeDecorationRoleInventory(data:raw,rolesData:OpenTypeMathResources.accentRolesData(.stixTwo)))
        XCTAssertEqual(try OpenTypeDecorationRoleInventory(data:raw,rolesData:bytes).physicalGlyphs.count,61)
    }
}
