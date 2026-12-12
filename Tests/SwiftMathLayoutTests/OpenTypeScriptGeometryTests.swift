import XCTest
@testable import SwiftMathLayout

final class OpenTypeScriptGeometryTests: XCTestCase {
    private func parameters() throws -> OpenTypeScriptParameters {
        try .init(up:8,upCramped:7,upperBottomMin:2,upperDropMax:5,down:4,lowerTopMax:4,lowerDropMin:3,
                  gapMin:6,upperBottomMaxWithLower:6,spaceAfter:1)
    }
    func testCombinedGapMovesUpperOnlyToItsCapThenDropsLower() throws {
        let base = try OpenTypeScriptExtent(bottom:-2,top:10,scalar:true)
        let upper = try OpenTypeScriptExtent(bottom:-3,top:8,scalar:true)
        let lower = try OpenTypeScriptExtent(bottom:0,top:7,scalar:true)
        let plan = try OpenTypeScriptGeometry.vertical(base:base,upper:upper,lower:lower,cramped:false,parameters:parameters())
        XCTAssertEqual(plan.upperRise,9); XCTAssertEqual(plan.lowerDrop,7)
        XCTAssertEqual((plan.upperRise-3)-(7-plan.lowerDrop),6)
    }
    func testCompositeBaselineDropsUseInkWhileScalarAndCrampedShiftsRemainDistinct() throws {
        let upper = try OpenTypeScriptExtent(bottom:-1,top:8,scalar:true)
        let lower = try OpenTypeScriptExtent(bottom:0,top:7,scalar:true)
        let scalar = try OpenTypeScriptExtent(bottom:-5,top:30,scalar:true)
        let box = try OpenTypeScriptExtent(bottom:-5,top:30,scalar:false)
        let a = try OpenTypeScriptGeometry.vertical(base:scalar,upper:upper,lower:nil,cramped:true,parameters:parameters())
        let b = try OpenTypeScriptGeometry.vertical(base:box,upper:upper,lower:lower,cramped:false,parameters:parameters())
        XCTAssertEqual(a.upperRise,7); XCTAssertEqual(b.upperRise,25); XCTAssertEqual(b.lowerDrop,8)
    }
    func testTwoHeightKernUsesBothGlyphsAndChoosesTheNonzeroMinimumSum() throws {
        let base = try OpenTypeScriptExtent(bottom:-2,top:10,scalar:true)
        let script = try OpenTypeScriptExtent(bottom:-1,top:4,scalar:true)
        var baseQueries: [Double] = [], scriptQueries: [Double] = []
        let kern = try OpenTypeScriptGeometry.horizontalKern(base:base,script:script,shift:8,upper:true,
            baseKern:{ y in baseQueries.append(y); return y < 8 ? 1 : 4 },
            scriptKern:{ y in scriptQueries.append(y); return y < 0 ? 6 : -2 })
        XCTAssertEqual(baseQueries,[7,10]); XCTAssertEqual(scriptQueries,[-1,2]); XCTAssertEqual(kern,2)
    }
    func testCompositeCornerIsZeroWithoutSuppressingScalarPeerKernOrSubscriptHeights() throws {
        let base = try OpenTypeScriptExtent(bottom:-2,top:10,scalar:false)
        let script = try OpenTypeScriptExtent(bottom:-1,top:4,scalar:true)
        var queries: [Double] = []
        let kern = try OpenTypeScriptGeometry.horizontalKern(base:base,script:script,shift:5,upper:false,
            baseKern:{ _ in XCTFail("Composite base must not query a pretend glyph"); return 99 },
            scriptKern:{ y in queries.append(y); return y == 4 ? -3 : 2 })
        XCTAssertEqual(queries,[4,3]); XCTAssertEqual(kern,-3)
    }
}
