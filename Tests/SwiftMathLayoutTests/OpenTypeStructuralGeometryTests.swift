import Testing
import SwiftMathModel
import SwiftMathFontData
@testable import SwiftMathLayout

/// Analytic point-space controls only, not a semantic projection, prepared font,
/// native result, independent image comparison or an admission of W23 routing.
private func radicalParameters(before: Double = 2, after: Double = -5, raise: Double = 0.6) throws -> OpenTypeRadicalParameters {
    try .init(gap:2,thickness:1,extraAscender:1,kernBeforeDegree:before,kernAfterDegree:after,degreeRaise:raise)
}

@Test func openTypeRadicalConstructionTargetAndExcessExtentRetainTheBarGap() throws {
    let body = try OpenTypeStructuralExtent(advance:10,bottom:-3,top:7), p = try radicalParameters()
    #expect(try OpenTypeRadicalGeometry.target(body:body,parameters:p) == 13)
    let ready = try OpenTypeRadicalGeometry.plan(body:body,surdAdvance:4,surdExtent:13,parameters:p)
    let larger = try OpenTypeRadicalGeometry.plan(body:body,surdAdvance:5,surdExtent:17,parameters:p)
    #expect(ready.ruleBottom == 9 && ready.radicalBottom == -3 && ready.logicalTop == 11)
    #expect(ready.advance == 14 && ready.bodyX == 4 && ready.ruleWidth == 10 && ready.paintsRule)
    #expect(larger.ruleBottom == ready.ruleBottom && larger.radicalBottom == -7 && larger.logicalBottom == -7)
    #expect(larger.advance == 15 && larger.degreeX == nil && larger.degreeBaseline == nil)
    #expect(throws:(any Error).self) {
        _ = try OpenTypeRadicalGeometry.plan(body:body,surdAdvance:4,surdExtent:12,parameters:p)
    }
}

@Test func openTypeRadicalDegreeUsesPhysicalSignHeightAndClampsOnlyItsKernEnvelope() throws {
    let body = try OpenTypeStructuralExtent(advance:10,bottom:-3,top:7)
    let degree = try OpenTypeStructuralExtent(advance:3,bottom:-1,top:4)
    let plan = try OpenTypeRadicalGeometry.plan(body:body,surdAdvance:4,surdExtent:13,degree:degree,parameters:radicalParameters())
    #expect(plan.degreeX == 2 && plan.radicalX == 2 && plan.bodyX == 6 && plan.advance == 16)
    #expect(try #require(plan.degreeBaseline) == 5.8)
    let clamped = try OpenTypeRadicalGeometry.plan(body:body,surdAdvance:4,surdExtent:13,degree:degree,
        parameters:radicalParameters(before:-10,after:-100,raise:0))
    #expect(clamped.degreeX == 0 && clamped.radicalX == 0 && clamped.advance == 14)
    #expect(clamped.degreeBaseline == -2)
    let high = try OpenTypeRadicalGeometry.plan(body:body,surdAdvance:4,surdExtent:13,
        degree:OpenTypeStructuralExtent(advance:3,bottom:-1,top:20),parameters:radicalParameters())
    #expect(high.logicalTop > plan.logicalTop)
}

@Test func openTypeRadicalEmptyBodyHasSignAndLogicalSpaceWithoutZeroAreaOverbar() throws {
    let empty = try OpenTypeStructuralExtent(advance:0,bottom:0,top:0), p = try radicalParameters()
    #expect(try OpenTypeRadicalGeometry.target(body:empty,parameters:p) == 3)
    let plan = try OpenTypeRadicalGeometry.plan(body:empty,surdAdvance:4,surdExtent:7,parameters:p)
    #expect(plan.advance == 4 && plan.ruleWidth == 0 && !plan.paintsRule)
    #expect(plan.logicalTop == 4 && plan.logicalBottom == -4)
}

@Test func openTypeLimitsSatisfyIndependentBaselineAndInkGapConstraintsForBothSides() throws {
    let base = try OpenTypeStructuralExtent(advance:10,bottom:-2,top:8)
    let upper = try OpenTypeStructuralExtent(advance:18,bottom:-3,top:4)
    let lower = try OpenTypeStructuralExtent(advance:6,bottom:-1,top:5)
    let p = try OpenTypeLimitParameters(upperGap:2,upperRise:1,lowerGap:3,lowerDrop:12)
    let plan = try OpenTypeLimitGeometry.plan(base:base,upper:upper,lower:lower,italicCorrection:4,parameters:p)
    #expect(plan.advance == 18 && plan.baseX == 2 && plan.upperX == 0 && plan.lowerX == 2)
    #expect(plan.upperBaseline == 13 && plan.lowerBaseline == -14)
    #expect(plan.logicalTop == 17 && plan.logicalBottom == -15)
    #expect(try #require(plan.upperBaseline)+upper.bottom-base.top >= p.upperGap)
    #expect(try #require(plan.upperBaseline)-base.top >= p.upperRise)
    #expect(base.bottom-(try #require(plan.lowerBaseline)+lower.top) >= p.lowerGap)
    #expect(base.bottom-(try #require(plan.lowerBaseline)) >= p.lowerDrop)
    let none = try OpenTypeLimitGeometry.plan(base:base,upper:nil,lower:nil,italicCorrection:4,parameters:p)
    #expect(none.advance == 10 && none.baseX == 0 && none.logicalTop == 8 && none.logicalBottom == -2)
    #expect(none.upperX == nil && none.lowerX == nil && none.upperBaseline == nil && none.lowerBaseline == nil)
}

@Test func openTypeStructuralGeometryRejectsNonfiniteUnderflowAndInvalidParametersWithoutFallback() throws {
    #expect(throws:(any Error).self) { _ = try radicalParameters(raise:1.01) }
    #expect(throws:(any Error).self) { _ = try radicalParameters(after:.nan) }
    #expect(throws:(any Error).self) { _ = try OpenTypeLimitParameters(upperGap:-1,upperRise:0,lowerGap:0,lowerDrop:0) }
    let huge = try OpenTypeStructuralExtent(advance:1,bottom:-Double.greatestFiniteMagnitude,top:Double.greatestFiniteMagnitude)
    #expect(throws:(any Error).self) { _ = try OpenTypeRadicalGeometry.target(body:huge,parameters:radicalParameters()) }
    let tiny = try OpenTypeRadicalParameters(gap:0,thickness:Double.leastNonzeroMagnitude,extraAscender:0,
        kernBeforeDegree:0,kernAfterDegree:0,degreeRaise:0)
    #expect(throws:(any Error).self) {
        _ = try OpenTypeRadicalGeometry.plan(body:OpenTypeStructuralExtent(advance:1,bottom:0,top:1),
            surdAdvance:1,surdExtent:1,parameters:tiny)
    }
    #expect(throws:(any Error).self) {
        _ = try OpenTypeLimitGeometry.plan(base:huge,upper:huge,lower:nil,italicCorrection:0,
            parameters:OpenTypeLimitParameters(upperGap:1,upperRise:1,lowerGap:1,lowerDrop:1))
    }
}
