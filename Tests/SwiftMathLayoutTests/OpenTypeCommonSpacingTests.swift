import Testing
import SwiftMathModel
import SwiftMathFontData
@testable import SwiftMathLayout

struct OpenTypeCommonSpacingTests {
    @Test func completePinnedEightClassTablesIncludingTightOperatorSpaces() {
        let classes: [AtomClass] = [.ordinary,.operator,.binary,.relation,.open,.close,.punctuation,.inner]
        let normal = [
            [0,3,4,5,0,0,0,3], [3,3,0,5,0,0,0,3],
            [4,4,0,0,4,0,0,4], [5,5,0,0,5,0,0,5],
            [0,0,0,0,0,0,0,0], [0,3,4,5,0,0,0,3],
            [3,3,0,5,3,3,3,3], [3,3,4,5,3,0,3,3]
        ]
        let tight = [
            [0,3,0,0,0,0,0,0], [3,3,0,0,0,0,0,0],
            [0,0,0,0,0,0,0,0], [0,0,0,0,0,0,0,0],
            [0,0,0,0,0,0,0,0], [0,3,0,0,0,0,0,0],
            [0,0,0,0,0,0,0,0], [0,3,0,0,0,0,0,0]
        ]
        for (i,a) in classes.enumerated() { for (j,b) in classes.enumerated() {
            #expect(OpenTypeCommonSpacing.mu(a,b,tight:false) == normal[i][j])
            #expect(OpenTypeCommonSpacing.mu(a,b,tight:true) == tight[i][j])
        } }
    }

    @Test func binaryCancellationPreservesGenuineBinaryAndOriginalClassInputs() {
        let original: [AtomClass] = [.open,.binary,.ordinary,.binary,.ordinary,.binary,.close]
        #expect(OpenTypeCommonSpacing.cancelled(original) == [.open,.ordinary,.ordinary,.binary,.ordinary,.ordinary,.close])
        #expect(original[1] == .binary)
        #expect(OpenTypeCommonSpacing.cancelled([.operator,.binary,.ordinary]) == [.operator,.ordinary,.ordinary])
        #expect(OpenTypeCommonSpacing.cancelled([.ordinary,.binary,.punctuation]) == [.ordinary,.ordinary,.punctuation])
        #expect(OpenTypeCommonSpacing.cancelled([]).isEmpty)
    }

    @Test func directedTargetScalingNeverUnderfillsThePointExtent() throws {
        for points in [0.0,0.1,1.7,13.123456789,1999.99] {
            for size in [0.01,7.7,20,33.3333333,4096] {
                let target = try OpenTypeConstructionScale.targetAtLeast(points,size:.init(size),unitsPerEm:1000)
                let actual = try OpenTypeFontData.scale(target,at:.init(size),unitsPerEm:1000)
                #expect(actual.value >= points)
            }
        }
        #expect(throws: (any Error).self) {
            try OpenTypeConstructionScale.targetAtLeast(-1,size:.init(20),unitsPerEm:1000)
        }
    }
}
