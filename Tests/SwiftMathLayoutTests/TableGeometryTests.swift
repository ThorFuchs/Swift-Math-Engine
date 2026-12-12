import Foundation
import XCTest
import SwiftMathModel
import SwiftMathFontData
@testable import SwiftMathLayout

/// Numerical Box unit controls, not source-to-native/font/drawing claims.
final class TableGeometryTests: XCTestCase {
    func testZeroRuleBudgetKeepsOrdinaryTableGeometry() throws {
        let rows = [[cell(10, 4, 2), cell(20, 5, 1)]]
        func geometry(_ budget: Int?) throws -> TableLayoutGeometry {
            try .measure(rows, alignmentFractions: [0, 1], beforeGaps: [0, 5], afterGaps: [5, 0],
                         strutHeight: 4, strutDepth: 2, axis: 1,
                         remainingDecorationOperations: budget, maximumCells: 4, maximumOperations: 20)
        }
        let absent = try geometry(nil), zero = try geometry(0), available = try geometry(20)
        for actual in [zero, available] {
            XCTAssertEqual(actual.box.width, absent.box.width)
            XCTAssertEqual(actual.box.height, absent.box.height)
            XCTAssertEqual(actual.box.depth, absent.box.depth)
            XCTAssertEqual(actual.rowBaselines, absent.rowBaselines)
            XCTAssertEqual(actual.columnOrigins, absent.columnOrigins)
            XCTAssertEqual(actual.placements.map(\.x), absent.placements.map(\.x))
            XCTAssertEqual(actual.decorationOperations, 0)
            XCTAssertEqual(actual.box.primitives.count, absent.box.primitives.count)
        }
    }
    private struct IndependentVectors: Decodable {
        let axisHeight, toleranceEm: Double
        let samples: [Sample]
        struct Sample: Decodable {
            let id: String
            let stretch: Double
            let align: [String]
            let gaps, outer: [Double]
            let jot: Double?
            let cells: [[[Double]]]
            let expected: Expected
        }
        struct Expected: Decodable {
            let columnWidths, rowHeights, rowDepths, baselinesUp: [Double]
            let offsets: [[Double]]
            let width, height, depth: Double
        }
    }
    private func cell(_ width: Double, _ height: Double, _ depth: Double, id: UInt32 = 1) -> Box {
        var value = Box(); value.width = width; value.height = height; value.depth = depth
        value.ink = .init(minX: 0, minY: -depth, maxX: width, maxY: height)
        value.primitives = [.glyph(.main, .init(rawValue: 1), 20, 0, 0, .init(rawValue: id))]
        return value
    }
    private func measure(_ rows: [[Box]], align: [Double], before: [Double], after: [Double],
                         h: Double = 16.8, d: Double = 7.2, axis: Double = 5,
                         jot: Double = 0, cells: Int = 256, ops: Int = 1024) throws -> TableLayoutGeometry {
        try .measure(rows, alignmentFractions: align, beforeGaps: before, afterGaps: after,
                     strutHeight: h, strutDepth: d, axis: axis, interRowDepth: jot,
                     maximumCells: cells, maximumOperations: ops)
    }
    func testTallRowsColumnMaximaAndCommonBaselinesPreservePrimitiveOwners() throws {
        let g = try measure([[cell(10,5,2,id:11),cell(30,25,4,id:17)],
                             [cell(30,20,12,id:29),cell(10,10,3,id:41)]],
                            align:[0.5,0.5],before:[0,10],after:[10,0])
        XCTAssertEqual(g.columnWidths,[30,30]); XCTAssertEqual(g.columnOrigins,[0,50])
        XCTAssertEqual(g.rowHeights,[25,20]); XCTAssertEqual(g.rowDepths,[7.2,12])
        XCTAssertEqual(g.box.width,80); XCTAssertEqual(g.box.height,37.1,accuracy:1e-12)
        XCTAssertEqual(g.box.depth,27.1,accuracy:1e-12)
        XCTAssertEqual(g.rowBaselines[0],12.1,accuracy:1e-12); XCTAssertEqual(g.rowBaselines[1],-15.1,accuracy:1e-12)
        XCTAssertEqual(g.placements.map(\.x),[10,50,0,60])
        var ids:[UInt32] = [], xs:[Double] = [], ys:[Double] = []
        for primitive in g.box.primitives {
            guard case .glyph(let face,let glyph,let size,let x,let y,let node)=primitive else { return XCTFail("Changed primitive kind") }
            XCTAssertEqual(face,.main); XCTAssertEqual(glyph.rawValue,1); XCTAssertEqual(size,20)
            ids.append(node.rawValue);xs.append(x);ys.append(y)
        }
        XCTAssertEqual(ids,[11,17,29,41]);XCTAssertEqual(xs,[10,50,0,60])
        XCTAssertEqual(ys[0],ys[1]);XCTAssertEqual(ys[2],ys[3])
    }
    func testLeftCenterRightOffsetsAndArrayExteriorInsetsAreSeparate() throws {
        let rows=[[cell(20,1,1),cell(20,1,1),cell(20,1,1)],
                  [cell(5,1,1),cell(5,1,1),cell(5,1,1)]]
        let g=try measure(rows,align:[0,0.5,1],before:[0,0,0],after:[10,10,0])
        XCTAssertEqual(g.columnOrigins,[0,30,60]);XCTAssertEqual(Array(g.placements.suffix(3)).map(\.x),[0,37.5,75])
        let a=try measure([[cell(10,1,1),cell(20,1,1)]],align:[0,1],before:[10,10],after:[10,10])
        XCTAssertEqual(a.box.width,70);XCTAssertEqual(a.columnOrigins,[10,40])
        let single=try measure([[cell(10,1,1)]],align:[0],before:[10],after:[10])
        XCTAssertEqual(single.box.width,30)
    }
    func testSmallMatrixUsesBothPinnedHalfGapsAndOneAbsoluteScriptScale() throws {
        let g=try measure([[cell(7,7,1),cell(14,7,1)]],align:[0.5,0.5],
                          before:[0,3.8892],after:[3.8892,0],h:8.4,d:3.6)
        XCTAssertEqual(g.box.width,28.7784,accuracy:1e-12)
        XCTAssertEqual(g.columnOrigins[1],14.7784,accuracy:1e-12)
        XCTAssertEqual(g.box.height,11,accuracy:1e-12);XCTAssertEqual(g.box.depth,1,accuracy:1e-12)
        XCTAssertEqual(g.rowBaselines[0],2.6,accuracy:1e-12)
    }
    func testCasesStrutsAndLiteralOneEmGapAreIndependentOfGlyphInk() throws {
        let g=try measure([[cell(10,10,2),cell(20,10,2)],[cell(10,10,2),cell(20,10,2)]],
                          align:[0,0],before:[0,0],after:[20,0],h:20.16,d:8.64)
        XCTAssertEqual(g.columnOrigins,[0,30]);XCTAssertEqual(g.box.width,50)
        XCTAssertEqual(g.box.height,33.8,accuracy:1e-12);XCTAssertEqual(g.box.depth,23.8,accuracy:1e-12)
        XCTAssertEqual(g.rowBaselines[0],13.64,accuracy:1e-12);XCTAssertEqual(g.rowBaselines[1],-15.16,accuracy:1e-12)
    }
    func testEmptyAndRaggedGeometryKeepLogicalStrutsWithoutSyntheticDrawing() throws {
        let empty=try measure([],align:[],before:[],after:[])
        XCTAssertEqual(empty.box.width,0);XCTAssertEqual(empty.box.height,0);XCTAssertEqual(empty.box.depth,0)
        XCTAssertTrue(empty.box.primitives.isEmpty);XCTAssertTrue(empty.placements.isEmpty)
        let g=try measure([[cell(10,1,1),cell(20,1,1)],[Box()]],align:[0.5,0.5],before:[0,10],after:[10,0])
        XCTAssertEqual(g.placements.count,3);XCTAssertEqual(g.box.primitives.count,2)
        XCTAssertEqual(g.box.width,50);XCTAssertEqual(g.box.height,29,accuracy:1e-12)
        XCTAssertEqual(g.box.depth,19,accuracy:1e-12)
    }
    func testNestedBoxesAreAtomicAndScalingDoublesAllPlacementCoordinates() throws {
        let inner=try measure([[cell(10,1,1),cell(20,1,1)]],align:[0.5,0.5],before:[0,10],after:[10,0])
        let outer=try measure([[inner.box],[cell(5,1,1)]],align:[0.5],before:[0],after:[0])
        XCTAssertEqual(outer.box.primitives.count,3);XCTAssertEqual(outer.box.atom,.ordinary)
        XCTAssertNil(outer.box.fragments);XCTAssertFalse(outer.box.isClasslessMiddle);XCTAssertFalse(outer.box.isSymbol)
        let a=try measure([[cell(10,5,2),cell(20,6,3)]],align:[0,1],before:[10,10],after:[10,10])
        let b=try measure([[cell(20,10,4),cell(40,12,6)]],align:[0,1],before:[20,20],after:[20,20],h:33.6,d:14.4,axis:10)
        XCTAssertEqual(b.box.width,2*a.box.width);XCTAssertEqual(b.box.height,2*a.box.height);XCTAssertEqual(b.box.depth,2*a.box.depth)
        for (x,y) in zip(a.placements,b.placements) {XCTAssertEqual(y.x,2*x.x);XCTAssertEqual(y.y,2*x.y)}
    }
    func testJotAffectsOnlyNonfinalRowDepthAndNoCellGlue() throws {
        let g=try measure([[cell(10,1,1)],[cell(10,1,1)]],align:[0],before:[0],after:[0],jot:6)
        XCTAssertEqual(g.rowDepths,[13.2,7.2]);XCTAssertEqual(g.box.width,10)
        XCTAssertEqual(g.box.height,32,accuracy:1e-12);XCTAssertEqual(g.box.depth,22,accuracy:1e-12)
        XCTAssertEqual(g.box.primitives.count,2)
    }
    func testDimensionOperationAndNonfiniteLimitsRejectBeforePublishingGeometry() throws {
        XCTAssertThrowsError(try measure([[cell(1,1,1),cell(1,1,1)]],align:[0],before:[0],after:[0]))
        XCTAssertThrowsError(try measure([[cell(1,1,1)]],align:[0.2],before:[0],after:[0]))
        XCTAssertThrowsError(try measure([[cell(1,1,1)]],align:[0],before:[-1],after:[0]))
        XCTAssertThrowsError(try measure([[cell(.infinity,1,1)]],align:[0],before:[0],after:[0]))
        XCTAssertThrowsError(try measure([[cell(1,1,1)]],align:[0],before:[0],after:[0],h:.nan))
        XCTAssertThrowsError(try measure([[cell(1,1,1),cell(1,1,1)]],align:[0,0],before:[0,0],after:[0,0],cells:1))
        XCTAssertThrowsError(try measure([[cell(1,1,1)]],align:[0],before:[0],after:[0],ops:0))
        XCTAssertThrowsError(try measure([[cell(.greatestFiniteMagnitude,1,1),cell(.greatestFiniteMagnitude,1,1)]],align:[0,0],before:[0,0],after:[0,0]))
    }
    func testIndependentA12FrozenGeometryVectorsAt20And40DrawingPoints() throws {
        let url=C04Support.repository.appendingPathComponent("Tests/Fixtures/Layout/table-geometry.expected.json")
        let oracle=try JSONDecoder().decode(IndependentVectors.self,from:Data(contentsOf:url))
        XCTAssertEqual(oracle.samples.count,6)
        for sample in oracle.samples {for nominal in [20.0,40.0] {
            let rows=try sample.cells.map { row in try row.map { values -> Box in
                guard values.count==3 else {throw ContractError.invalid("Malformed independent numeric vector")}
                var b=Box();b.width=values[0]*nominal;b.height=values[1]*nominal;b.depth=values[2]*nominal;return b
            }}
            let columns=sample.align.count
            XCTAssertEqual(sample.outer.count,2);XCTAssertEqual(sample.gaps.count,max(0,columns-1))
            let fractions=try sample.align.map { value -> Double in
                switch value {case "l":0;case "c":0.5;case "r":1;default:throw ContractError.invalid("Unknown independent alignment")}
            }
            var before=Array(repeating:0.0,count:columns),after=before
            if columns>0 {before[0]=sample.outer[0]*nominal;after[columns-1]=sample.outer[1]*nominal}
            for c in 1..<columns {before[c]=sample.gaps[c-1]*nominal}
            let skip=1.2*sample.stretch*nominal
            let actual=try measure(rows,align:fractions,before:before,after:after,h:0.7*skip,d:0.3*skip,axis:oracle.axisHeight*nominal,jot:(sample.jot ?? 0)*nominal)
            let expected=sample.expected,tolerance=oracle.toleranceEm*nominal
            XCTAssertEqual(actual.box.width,expected.width*nominal,accuracy:tolerance,sample.id)
            XCTAssertEqual(actual.box.height,expected.height*nominal,accuracy:tolerance,sample.id)
            XCTAssertEqual(actual.box.depth,expected.depth*nominal,accuracy:tolerance,sample.id)
            for (a,b) in zip(actual.columnWidths,expected.columnWidths) {XCTAssertEqual(a,b*nominal,accuracy:tolerance,sample.id)}
            for (a,b) in zip(actual.rowHeights,expected.rowHeights) {XCTAssertEqual(a,b*nominal,accuracy:tolerance,sample.id)}
            for (a,b) in zip(actual.rowDepths,expected.rowDepths) {XCTAssertEqual(a,b*nominal,accuracy:tolerance,sample.id)}
            for (a,b) in zip(actual.rowBaselines,expected.baselinesUp) {XCTAssertEqual(a,b*nominal,accuracy:tolerance,sample.id)}
            for placement in actual.placements {
                let c=placement.column,r=placement.row
                let prefix=sample.outer[0]+expected.columnWidths.prefix(c).reduce(0,+)+sample.gaps.prefix(c).reduce(0,+)
                XCTAssertEqual(placement.x,(prefix+expected.offsets[r][c])*nominal,accuracy:tolerance,sample.id)
                XCTAssertEqual(placement.y,expected.baselinesUp[r]*nominal,accuracy:tolerance,sample.id)
            }
        }}
    }
}
