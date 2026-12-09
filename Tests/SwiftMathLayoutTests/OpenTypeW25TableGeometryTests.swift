import Testing
import SwiftMathModel
@testable import SwiftMathLayout

/// Bounded math-grid vector controls, never source/Core/native table evidence.
struct OpenTypeW25TableGeometryTests {
    private func cell(_ id: UInt32, _ width: Double, _ bottom: Double = -2, _ top: Double = 6) throws -> OpenTypeTableGeometry.Cell {
        .init(nodeID:.init(rawValue:id),extent:try .init(advance:width,bottom:bottom,top:top))
    }

    @Test func asymmetricCellsAlignInOriginalColumnsAndKeepOriginalIDsAndOrder() throws {
        let rows = try [[cell(401,10),cell(19,20),cell(87,30)],
                        [cell(2,20),cell(500,10),cell(3,10)]]
        let p = try OpenTypeTableGeometry.plan(rows:rows,alignments:[.left,.center,.right],
            columnGaps:[2,4],rowGaps:[3],strutTop:6,strutDepth:2,axis:5)
        #expect(p.advance == 76 && p.columnWidths == [20,20,30])
        #expect(p.cells.map(\.nodeID) == [401,19,87,2,500,3].map { NodeID(rawValue:UInt32($0)) })
        #expect(p.cells.map(\.x) == [0,22,46,0,27,66])
        #expect(p.cells.map(\.row) == [0,0,0,1,1,1] && p.cells.map(\.column) == [0,1,2,0,1,2])
        #expect(p.rowBaselines == [8.5,-2.5])
        #expect(p.logicalTop == 14.5 && p.logicalBottom == -4.5)
    }

    @Test func authoredOnePointGapSurvivesAxisTranslationAndSignedGapRemainsExplicit() throws {
        let rows = try [[cell(9,10)],[cell(77,10)]]
        let normal = try OpenTypeTableGeometry.plan(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[0],strutTop:6,strutDepth:2,axis:5)
        let extra = try OpenTypeTableGeometry.plan(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[1],strutTop:6,strutDepth:2,axis:5)
        #expect(normal.rowBaselines[0]-normal.rowBaselines[1] == 8)
        #expect(extra.rowBaselines[0]-extra.rowBaselines[1] == 9)
        #expect(extra.logicalTop-extra.logicalBottom == normal.logicalTop-normal.logicalBottom+1)
        let overlap = try OpenTypeTableGeometry.plan(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[-1],strutTop:6,strutDepth:2,axis:5)
        #expect(overlap.rowBaselines[0]-overlap.rowBaselines[1] == 7)
        #expect((overlap.logicalTop+overlap.logicalBottom)/2 == 5)
    }

    @Test func zeroInkCellsRetainAdvanceStrutsAndEmptyTableHasNoColumns() throws {
        let rows = try [[cell(18,12,0,0),cell(33,0,0,0)]]
        let p = try OpenTypeTableGeometry.plan(rows:rows,alignments:[.left,.right],columnGaps:[3],rowGaps:[],strutTop:6,strutDepth:2,axis:5)
        #expect(p.advance == 15 && p.logicalTop-p.logicalBottom == 8)
        #expect(p.cells.count == 2 && p.cells[1].nodeID.rawValue == 33)
        let empty = try OpenTypeTableGeometry.plan(rows:[],alignments:[],columnGaps:[],rowGaps:[],strutTop:6,strutDepth:2,axis:5)
        #expect(empty.advance == 0 && empty.cells.isEmpty && empty.rowBaselines.isEmpty)
    }

    @Test func positiveDepthMinimumIsAbsorbedByAnAlreadyDeepActualCell() throws {
        let rows = try [[cell(9,10,-20,6)],[cell(10,10)]]
        let control = try OpenTypeTableGeometry.plan(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[0],strutTop:6,strutDepth:2,axis:5)
        let absorbed = try OpenTypeTableGeometry.plan(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[0],strutTop:6,strutDepth:2,axis:5,rowDepthMinimums:[5,2])
        #expect(control.rowBaselines == absorbed.rowBaselines)
        let larger = try OpenTypeTableGeometry.plan(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[0],strutTop:6,strutDepth:2,axis:5,rowDepthMinimums:[30,2])
        #expect(larger.rowBaselines[0]-larger.rowBaselines[1] == control.rowBaselines[0]-control.rowBaselines[1]+10)
        #expect(throws:(any Error).self) {
            try OpenTypeTableGeometry.plan(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[0],strutTop:6,strutDepth:2,axis:5,rowDepthMinimums:[5])
        }
    }

    @Test func shapeIdentityAndBudgetFailuresDoNotAllocateAnUnboundedGrid() throws {
        let c = try cell(1,10)
        #expect(throws:(any Error).self) {
            try OpenTypeTableGeometry.plan(rows:[[c],[c]],alignments:[.left],columnGaps:[],rowGaps:[1],strutTop:6,strutDepth:2,axis:5)
        }
        #expect(throws:(any Error).self) {
            try OpenTypeTableGeometry.plan(rows:[[c],[]],alignments:[.left],columnGaps:[],rowGaps:[1],strutTop:6,strutDepth:2,axis:5)
        }
        #expect(throws:(any Error).self) {
            try OpenTypeTableGeometry.plan(rows:Array(repeating:[],count:TableContract.maximumRows+1),alignments:[],columnGaps:[],rowGaps:[],strutTop:6,strutDepth:2,axis:5)
        }
        #expect(throws:(any Error).self) {
            try OpenTypeTableGeometry.plan(rows:Array(repeating:Array(repeating:c,count:256),count:65),
                alignments:Array(repeating:.left,count:256),columnGaps:Array(repeating:1,count:255),
                rowGaps:Array(repeating:1,count:64),strutTop:6,strutDepth:2,axis:5)
        }
        #expect(throws:(any Error).self) {
            try OpenTypeTableGeometry.plan(rows:[[c]],alignments:[.left],columnGaps:[],rowGaps:[0],strutTop:6,strutDepth:2,axis:5)
        }
        #expect(try OpenTypeTableGeometry.plan(rows:[[c]],alignments:[.left],columnGaps:[],rowGaps:[],strutTop:6,strutDepth:2,axis:5).cells.count == 1)
    }
}
