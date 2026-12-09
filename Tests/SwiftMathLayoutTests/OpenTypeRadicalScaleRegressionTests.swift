import Testing
import SwiftMathModel
import SwiftMathFontData
@testable import SwiftMathLayout

/// Cross-module unit contract, not a native measurement or a fitted image.
struct OpenTypeRadicalScaleRegressionTests {
    @Test func directedCeilingUsesTheMaterializationOperationRatherThanAnEquivalentRealNumberFormula() throws {
        let required = Double(bitPattern:0x407e8e62ecf70119)
        let oldAcceptedDU = try FontDesignUnits(Double(bitPattern:0x40d7df3d4920f8db))
        let size = try DrawingPoints(20)
        let actualOld = try OpenTypeFontData.scale(oldAcceptedDU,at:size,unitsPerEm:1000)
        // This exact old certificate materializes one representable point below
        // the requirement. No tolerance can turn that into a valid construction.
        #expect(actualOld.value.bitPattern == 0x407e8e62ecf70118)
        #expect(actualOld.value < required)
        let correctedDU = try OpenTypeConstructionScale.targetAtLeast(required,size:size,unitsPerEm:1000)
        let actualCorrected = try OpenTypeFontData.scale(correctedDU,at:size,unitsPerEm:1000)
        #expect(correctedDU.value > oldAcceptedDU.value)
        #expect(actualCorrected.value >= required)

        let body = try OpenTypeStructuralExtent(advance:1,bottom:0,top:required-1)
        let parameters = try OpenTypeRadicalParameters(gap:0,thickness:1,extraAscender:0,
            kernBeforeDegree:0,kernAfterDegree:0,degreeRaise:0)
        let target = try OpenTypeRadicalGeometry.target(body:body,parameters:parameters)
        #expect(target.bitPattern == required.bitPattern)
        do {
            _ = try OpenTypeRadicalGeometry.plan(body:body,surdAdvance:1,surdExtent:actualOld.value,parameters:parameters)
            Issue.record("The original strict radical extent guard was weakened")
        } catch let failure as ContractError {
            #expect(failure == .invalid("Insufficient OpenType radical construction extent"))
        }
        _ = try OpenTypeRadicalGeometry.plan(body:body,surdAdvance:1,surdExtent:actualCorrected.value,parameters:parameters)
    }
}
