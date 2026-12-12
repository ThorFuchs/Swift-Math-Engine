import XCTest
import SwiftMathModel
@testable import SwiftMathLayout

/// Independent arithmetic controls; not source/native/optical observations.
final class OpenTypeW26TableRuleGeometryTests: XCTestCase {
    private func cell(_ id: UInt32, width: Double = 0) throws -> OpenTypeTableGeometry.Cell {
        .init(nodeID:.init(rawValue:id),extent:try .init(advance:width,bottom:0,top:0))
    }
    private func rule(_ boundary: Int, style: TableRuleStyle = .solid) throws -> TableRule {
        let source = SourceDocument(key:.init(documentID:"C26.rule.vector",revision:1),text:"vector",profile:.katex019)
        return .init(boundary:boundary,style:style,origin:.init(spans:[try source.span(0..<6)]))
    }

    func testPinnedCursorKeepsRepeatedHorizontalReferencesDistinctFromRowsAndInk() throws {
        let rows = try [[cell(92)],[cell(7)]]
        let plan = try OpenTypeTableGeometry.planSourceFrame(rows:rows,alignments:[.center],columnGaps:[],rowGaps:[0],
            strutTop:16.8,strutDepth:7.2,axis:5,horizontalRuleCounts:[2,2,2],ruleGap:5)
        XCTAssertEqual(plan.rowBaselines[0],14.7,accuracy:1e-12)
        XCTAssertEqual(plan.rowBaselines[1],-14.3,accuracy:1e-12)
        XCTAssertEqual(plan.frameTop-plan.frameBottom,63,accuracy:1e-12)
        let references = plan.horizontalRuleY.flatMap { $0 }
        for (actual,expected) in zip(references,[36.5,31.5,7.5,2.5,-21.5,-26.5]) {
            XCTAssertEqual(actual,expected,accuracy:1e-12)
        }
        XCTAssertEqual(plan.logicalTop,31.5,accuracy:1e-12)
        XCTAssertEqual(plan.logicalBottom,-21.5,accuracy:1e-12)
        let rules = try [0,0,1,1,2,2].map { try rule($0) }
        let strokes = try OpenTypeTableRuleGeometry.plan(table:plan,horizontal:rules,vertical:[],padding:10,
            halfColumn:10,thickness:0.8,repeatGap:4,operationLimit:6)
        XCTAssertEqual(strokes.count,6)
        XCTAssertEqual(strokes.first!.y+strokes.first!.height,37.3,accuracy:1e-12)
        XCTAssertEqual(strokes.last!.y,-26.5,accuracy:1e-12)
        XCTAssertEqual(strokes.map(\.sourceRule),rules)
    }

    func testVerticalRulesKeepZeroAdvanceAndOnlyRepeatedSeparationMovesColumns() throws {
        let rows = try [[cell(21,width:10),cell(39,width:10)]]
        let plan = try OpenTypeTableGeometry.planSourceFrame(rows:rows,alignments:[.left,.left],columnGaps:[20],rowGaps:[],
            strutTop:6,strutDepth:2,axis:5,horizontalRuleCounts:[0,0],columnBoundaryGaps:[4,4,4])
        XCTAssertEqual(plan.advance,52)
        XCTAssertEqual(plan.columnOrigins,[4,38])
        let rules = try [0,0,1,1,2,2].map { try rule($0) }
        let strokes = try OpenTypeTableRuleGeometry.plan(table:plan,horizontal:[],vertical:rules,padding:10,
            halfColumn:10,thickness:0.8,repeatGap:4,operationLimit:6)
        for (actual,expected) in zip(strokes.map { $0.x+$0.width/2 },[0.0,4,34,38,68,72]) {
            XCTAssertEqual(actual,expected,accuracy:1e-12)
        }
        XCTAssertTrue(strokes.allSatisfy { !$0.horizontal && $0.height == 8 })
        XCTAssertEqual(strokes.map(\.sourceRule),rules)
        XCTAssertThrowsError(try OpenTypeTableRuleGeometry.plan(table:plan,horizontal:[],vertical:rules,padding:10,
            halfColumn:10,thickness:0.8,repeatGap:4,operationLimit:5))
    }

    func testNativeDashPatternClipsEndWithoutChangingOriginalSpanAndCapsBeforeEmission() throws {
        let rows = try [[cell(1,width:20)]]
        let plan = try OpenTypeTableGeometry.planSourceFrame(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[],
            strutTop:6,strutDepth:2,axis:0,horizontalRuleCounts:[1,0])
        let rules = try [rule(0,style:.dashed)]
        let strokes = try OpenTypeTableRuleGeometry.plan(table:plan,horizontal:rules,vertical:[],padding:0,
            halfColumn:0,thickness:1,repeatGap:4,operationLimit:4)
        XCTAssertEqual(strokes.map(\.x),[0,6,12,18])
        XCTAssertEqual(strokes.map(\.width),[3,3,3,2])
        XCTAssertEqual(strokes.last!.x+strokes.last!.width,20)
        XCTAssertThrowsError(try OpenTypeTableRuleGeometry.plan(table:plan,horizontal:rules,vertical:[],padding:0,
            halfColumn:0,thickness:1,repeatGap:4,operationLimit:3))
    }

    func testInvertedFlowRefusesVerticalStrokeWithoutClampingOrPoisoningNextPlan() throws {
        let rows = try [[cell(31,width:10)]]
        let inverted = try OpenTypeTableGeometry.planSourceFrame(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[],
            strutTop:6,strutDepth:2,axis:5,trailingRowGap:-20,horizontalRuleCounts:[0,0])
        XCTAssertLessThan(inverted.frameTop,inverted.frameBottom)
        let vertical = try [rule(0)]
        XCTAssertThrowsError(try OpenTypeTableRuleGeometry.plan(table:inverted,horizontal:[],vertical:vertical,padding:10,
            halfColumn:10,thickness:0.8,repeatGap:4,operationLimit:1))
        XCTAssertThrowsError(try OpenTypeTableRuleGeometry.counts(try [rule(1),rule(0)],boundaries:2))
        let normal = try OpenTypeTableGeometry.planSourceFrame(rows:rows,alignments:[.left],columnGaps:[],rowGaps:[],
            strutTop:6,strutDepth:2,axis:5,horizontalRuleCounts:[0,0])
        XCTAssertEqual(try OpenTypeTableRuleGeometry.plan(table:normal,horizontal:[],vertical:vertical,padding:10,
            halfColumn:10,thickness:0.8,repeatGap:4,operationLimit:1).count,1)
    }
}
