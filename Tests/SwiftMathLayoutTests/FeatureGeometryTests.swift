import XCTest
import SwiftMathModel
@testable import SwiftMathLayout

/// Independent fixed numerical controls. These are neither source nor native evidence.
final class FeatureGeometryTests: XCTestCase {
    private func box(_ width: Double, _ height: Double, _ depth: Double) -> Box {
        var b = Box(); b.width = width; b.height = height; b.depth = depth; return b
    }
    private func fraction(_ thickness: FractionThickness, display: Bool = false, continued: Bool = false,
                          numerator: Box? = nil, denominator: Box? = nil) throws -> FeatureGeometry.Fraction {
        try FeatureGeometry.fraction(numerator: numerator ?? box(12,6,2), denominator: denominator ?? box(9,8,2),
            intent: .init(command: continued ? .cfrac : .genfrac, style: .inherited, thickness: thickness),
            nominal: 20, style: Style(level: 1, cramped: false).explicit(display ? .display : .text), settings: .standard)
    }
    func testLinesKeepThreeRuleGapAndSeparateInvisibleOuterKern() throws {
        let over = try FeatureGeometry.line(above: true, height: 10, depth: 4, em: 20, theta: 0.8)
        XCTAssertEqual(over.bottom,12.4,accuracy:1e-12); XCTAssertEqual(over.height,14)
        XCTAssertEqual(over.depth,4); XCTAssertEqual(over.bottom+over.thickness,13.2,accuracy:1e-12)
        let under = try FeatureGeometry.line(above: false, height: 10, depth: 4, em: 20, theta: 0.8)
        XCTAssertEqual(under.bottom,-7.2,accuracy:1e-12); XCTAssertEqual(under.depth,8)
        XCTAssertEqual(under.height,10); XCTAssertEqual(under.bottom+under.thickness,-6.4,accuracy:1e-12)
        XCTAssertThrowsError(try FeatureGeometry.line(above:true,height:0,depth:0,em:1,theta:0))
    }
    func testFractionShiftsUseAxisRuleClearanceAndDisplayParameters() throws {
        let text = try fraction(.defaultRule)
        XCTAssertEqual(text.numeratorShift,8.2,accuracy:1e-12)
        XCTAssertEqual(text.denominatorShift,6.9,accuracy:1e-12)
        XCTAssertEqual(text.ruleBottom,4.6,accuracy:1e-12); XCTAssertEqual(text.ruleThickness,0.8,accuracy:1e-12)
        XCTAssertEqual(text.contentWidth,12)
        let display = try fraction(.defaultRule,display:true)
        XCTAssertEqual(display.numeratorShift,13.54,accuracy:1e-12)
        XCTAssertEqual(display.denominatorShift,13.72,accuracy:1e-12)
        let noBar = try fraction(.none,numerator:box(12,6,8),denominator:box(9,12,2))
        XCTAssertEqual(noBar.numeratorShift,12.19,accuracy:1e-12)
        XCTAssertEqual(noBar.denominatorShift,10.21,accuracy:1e-12)
        XCTAssertEqual(noBar.ruleThickness,0)
    }
    func testExplicitZeroAndNegativeAreNoBarAndContinuedStrutIsDistinct() throws {
        let absent = try fraction(.none)
        for value in [0.0,-0.0,-2] {
            let explicit = try fraction(.explicit(.init(value:value,unit:.pt)))
            XCTAssertEqual(explicit.numeratorShift,absent.numeratorShift)
            XCTAssertEqual(explicit.denominatorShift,absent.denominatorShift)
            XCTAssertEqual(explicit.ruleThickness,0)
        }
        let continued = try fraction(.defaultRule,display:true,continued:true)
        XCTAssertEqual(continued.numeratorHeight,17,accuracy:1e-12)
        XCTAssertEqual(continued.numeratorDepth,7,accuracy:1e-12)
        XCTAssertEqual(continued.numeratorShift,14.8,accuracy:1e-12)
        XCTAssertEqual(try fraction(.explicit(.init(value:1,unit:.pt))).ruleThickness,2)
    }
    func testFifteenUnitsConvertOnceAndStyleQuadIsNotTextQuad() throws {
        XCTAssertEqual(FeatureLengthUnit.allCases.count,15)
        let text = Style(level: 1, cramped: false).explicit(.text), script = Style(level: 1, cramped: false).explicit(.script)
        XCTAssertEqual(try FeatureGeometry.lengthPoints(.init(value:0.5,unit:.pt),nominal:20,style:script,settings:.standard),1)
        XCTAssertEqual(try FeatureGeometry.lengthPoints(.init(value:1,unit:.em),nominal:20,style:script,settings:.standard),20)
        XCTAssertEqual(try FeatureGeometry.lengthPoints(.init(value:1,unit:.ex),nominal:20,style:script,settings:.standard),8.62,accuracy:1e-12)
        XCTAssertEqual(try FeatureGeometry.lengthPoints(.init(value:3,unit:.mu),nominal:20,style:script,settings:.standard),2.7323333333333335,accuracy:1e-12)
        XCTAssertEqual(try FeatureGeometry.lengthPoints(.init(value:1,unit:.in),nominal:20,style:text,settings:.standard),144.54,accuracy:1e-12)
        XCTAssertEqual(try FeatureGeometry.lengthPoints(.init(value:1024,unit:.sp),nominal:20,style:text,settings:.standard),0.03125)
        for unit in FeatureLengthUnit.allCases {
            XCTAssertTrue(try FeatureGeometry.lengthPoints(.init(value:1,unit:unit),nominal:20,style:text,settings:.standard).isFinite)
        }
        XCTAssertThrowsError(try FeatureGeometry.lengthPoints(.init(value:.infinity,unit:.em),nominal:20,style:text,settings:.standard))
        XCTAssertThrowsError(try FeatureGeometry.lengthPoints(.init(value:1,unit:.sp),nominal:.leastNonzeroMagnitude,style:text,settings:.standard))
    }
    func testAllFinitePathsAreConvertedAndAggregateBudgetCannotBeResetBySiblings() throws {
        XCTAssertEqual(FeaturePathData.paths.count,19)
        XCTAssertEqual(FeaturePathData.paths.values.reduce(0) { $0+$1.count },312)
        var work = FeatureWorkBudget()
        let paths = FeaturePathData.paths.keys.sorted().map {
            FeaturePathDrawing(name:$0,scaleX:0.02,scaleY:0.02,x:3,top:10,
                               clip:.init(minX:0,minY:-10000,maxX:10000,maxY:10000))
        }
        try work.charge(paths,limit:312); XCTAssertEqual(work.elements,312)
        XCTAssertThrowsError(try work.charge([paths[0]],limit:312))
        for path in paths { XCTAssertEqual(try path.elements().count,path.elementCount) }
        let vec = FeaturePathDrawing(name:"vec",scaleX:0.02,scaleY:0.02,x:3,top:10,
                                     clip:.init(minX:3,minY:-4.28,maxX:12.42,maxY:10))
        guard case .move(let start) = try XCTUnwrap(vec.elements().first) else { return XCTFail("No real path start") }
        XCTAssertEqual(start.x.value,10.54,accuracy:1e-12); XCTAssertEqual(start.y.value,9.6,accuracy:1e-12)
        let moved = try XCTUnwrap(vec.translated(7,-2).conservativeInk())
        let original = try XCTUnwrap(vec.conservativeInk())
        XCTAssertEqual(moved.minX,original.minX+7,accuracy:1e-12)
        XCTAssertEqual(moved.maxY,original.maxY-2,accuracy:1e-12)
    }
}
