import Testing
import SwiftMathModel
@testable import SwiftMathLayout

/// Source-equation geometry vectors. Not native/source/runtime observations.
struct OpenTypeW26TableFrameTests {
    private func cell(_ id: UInt32, top: Double = 6) throws -> OpenTypeTableGeometry.Cell {
        .init(nodeID:.init(rawValue:id),extent:try .init(advance:10,bottom:-2,top:top))
    }

    @Test func trailingNegativeDistanceTranslatesRowsWithoutDeletingLogicalStruts() throws {
        let rows = try [[cell(8)],[cell(91)]]
        let normal = try OpenTypeTableGeometry.planSourceFrame(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[0],
            strutTop:6,strutDepth:2,axis:5)
        let trailing = try OpenTypeTableGeometry.planSourceFrame(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[0],
            strutTop:6,strutDepth:2,axis:5,trailingRowGap:-4)
        #expect(normal.rowBaselines == [7,-1])
        #expect(trailing.rowBaselines == [5,-3])
        #expect(trailing.cells.map(\.nodeID) == normal.cells.map(\.nodeID))
        #expect(trailing.advance == normal.advance)
        #expect(trailing.logicalTop == 11 && trailing.logicalBottom == -5)
        #expect(trailing.logicalTop-trailing.logicalBottom == normal.logicalTop-normal.logicalBottom)
        #expect(trailing.frameTop == 11 && trailing.frameBottom == -1)
        #expect((trailing.frameTop+trailing.frameBottom)/2 == 5)
    }

    @Test func overlappingRowsKeepSourceFlowOffsetInsteadOfRecenteringVisibleUnion() throws {
        let rows = try [[cell(9)],[cell(50,top:20)],[cell(11)]]
        let flow = try OpenTypeTableGeometry.planSourceFrame(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[-40,0],
            strutTop:6,strutDepth:2,axis:5)
        #expect(flow.rowBaselines == [-2,16,8])
        #expect(flow.logicalTop == 36 && flow.logicalBottom == -4)
        #expect(flow.frameTop == 4 && flow.frameBottom == 6) // signed frame, not a rectangle
        let old = try OpenTypeTableGeometry.plan(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[-40,0],
            strutTop:6,strutDepth:2,axis:5)
        #expect(old.rowBaselines == [-13,5,-3]) // historical v1 remains separately addressable
        #expect(old.logicalTop == 25 && old.logicalBottom == -15)
    }

    @Test func ordinaryRowsAndDepthMinimaConservePreviousGeometry() throws {
        let rows = try [[cell(1)],[cell(2)]]
        for gap in [-1.0,0,3] {
            let old = try OpenTypeTableGeometry.plan(rows:rows,alignments:[.center],columnGaps:[],rowGaps:[gap],
                strutTop:6,strutDepth:2,axis:5,rowDepthMinimums:[5,2])
            let flow = try OpenTypeTableGeometry.planSourceFrame(rows:rows,alignments:[.center],columnGaps:[],rowGaps:[gap],
                strutTop:6,strutDepth:2,axis:5,rowDepthMinimums:[5,2])
            #expect(flow.rowBaselines == old.rowBaselines)
            #expect(flow.logicalTop == old.logicalTop && flow.logicalBottom == old.logicalBottom)
            #expect(flow.advance == old.advance)
        }
    }

    @Test func invalidTrailingInputsRefuseAndNextBoundedPlanStillWorks() throws {
        let rows = try [[cell(5)]]
        for gap in [1.0,Double.nan,Double.infinity] {
            #expect(throws:(any Error).self) {
                try OpenTypeTableGeometry.planSourceFrame(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[],
                    strutTop:6,strutDepth:2,axis:5,trailingRowGap:gap)
            }
        }
        #expect(throws:(any Error).self) {
            try OpenTypeTableGeometry.planSourceFrame(rows:[],alignments:[],columnGaps:[],rowGaps:[],
                strutTop:6,strutDepth:2,axis:5,trailingRowGap:-1)
        }
        let normal = try OpenTypeTableGeometry.planSourceFrame(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[],
            strutTop:6,strutDepth:2,axis:5,trailingRowGap:-1)
        #expect(normal.rowBaselines == [2.5] && normal.cells.count == 1)
    }
}
