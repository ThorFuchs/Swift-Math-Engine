import XCTest
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources
@testable import SwiftMathLayout

/// Direct geometry/raw-data controls. Synthetic extents are not rendered-source
/// evidence and cannot create a trusted preparation snapshot.
final class OpenTypeFractionGeometryTests: XCTestCase {
    func testAsymmetricChildrenClearBothRuleEdgesAndCenterAdvances() throws {
        let p = try OpenTypeFractionParameters(axis:5,thickness:2,numeratorShift:4,denominatorShift:6,numeratorGap:3,denominatorGap:4)
        let n = try OpenTypeFractionExtent(advance:8,bottom:-5,top:3)
        let d = try OpenTypeFractionExtent(advance:12,bottom:-2,top:17)
        let plan = try OpenTypeFractionGeometry.plan(numerator:n,denominator:d,parameters:p)
        XCTAssertEqual(plan.advance,12); XCTAssertEqual(plan.numeratorX,2); XCTAssertEqual(plan.denominatorX,0)
        XCTAssertEqual(plan.numeratorRise,14); XCTAssertEqual(plan.denominatorDrop,17)
        XCTAssertEqual(n.bottom+plan.numeratorRise-(plan.ruleBottom+plan.ruleThickness),3)
        XCTAssertEqual(plan.ruleBottom-(d.top-plan.denominatorDrop),4)
        XCTAssertEqual(plan.logicalTop,17); XCTAssertEqual(plan.logicalBottom,-19)
    }
    func testEmptyAndNestedEmptyChildrenKeepLogicalExtentsWithoutPainting() throws {
        // Retained STIX ordinary constants converted at20pt; synthetic kernel inputs.
        let p = try OpenTypeFractionParameters(axis:5.16,thickness:1.36,numeratorShift:11.7,denominatorShift:11.7,numeratorGap:1.36,denominatorGap:1.36)
        let empty = try OpenTypeFractionExtent(advance:0,bottom:0,top:0)
        let first = try OpenTypeFractionGeometry.plan(numerator:empty,denominator:empty,parameters:p)
        XCTAssertFalse(first.paintsRule); XCTAssertEqual(first.advance,0)
        XCTAssertEqual(first.logicalTop,11.7,accuracy:1e-12); XCTAssertEqual(first.logicalBottom,-11.7,accuracy:1e-12)
        let nested = try OpenTypeFractionExtent(advance:0,bottom:first.logicalBottom,top:first.logicalTop)
        let second = try OpenTypeFractionGeometry.plan(numerator:nested,denominator:empty,parameters:p)
        XCTAssertFalse(second.paintsRule)
        XCTAssertGreaterThan(second.logicalTop,first.logicalTop)
        XCTAssertEqual(nested.bottom+second.numeratorRise-(second.ruleBottom+second.ruleThickness),1.36,accuracy:1e-12)
    }
    func testFractionTransitionsDifferFromScriptsAndCrampOnlyDenominatorImplicitly() {
        let display = OpenTypeStyle(math:.display,cramped:false)
        XCTAssertEqual(display.upper.math,.script); XCTAssertEqual(display.numerator.math,.text)
        for math in [MathStyle.display,.text,.script,.scriptScript] {
            let local = OpenTypeStyle(math:math,cramped:false)
            XCTAssertEqual(local.numerator.math,local.denominator.math)
            XCTAssertFalse(local.numerator.cramped); XCTAssertTrue(local.denominator.cramped)
            let cramped = OpenTypeStyle(math:math,cramped:true)
            XCTAssertTrue(cramped.numerator.cramped)
            XCTAssertEqual(cramped.fraction(.display).math,.display)
            XCTAssertFalse(cramped.fraction(.display).cramped)
            XCTAssertEqual(cramped.fraction(.text).numerator.math,.script)
        }
    }
    func testInvalidAndUnrepresentableFractionGeometryFailsWithoutTinyRuleSubstitution() throws {
        XCTAssertThrowsError(try OpenTypeFractionParameters(axis:0,thickness:0,numeratorShift:1,denominatorShift:1,numeratorGap:1,denominatorGap:1))
        XCTAssertThrowsError(try OpenTypeFractionExtent(advance:-1,bottom:0,top:0))
        let empty = try OpenTypeFractionExtent(advance:0,bottom:0,top:0)
        let tiny = try OpenTypeFractionParameters(axis:5,thickness:.leastNonzeroMagnitude,numeratorShift:1,denominatorShift:1,numeratorGap:1,denominatorGap:1)
        XCTAssertThrowsError(try OpenTypeFractionGeometry.plan(numerator:empty,denominator:empty,parameters:tiny))
        let huge = try OpenTypeFractionParameters(axis:Double.greatestFiniteMagnitude,thickness:Double.greatestFiniteMagnitude,numeratorShift:1,denominatorShift:1,numeratorGap:1,denominatorGap:1)
        XCTAssertThrowsError(try OpenTypeFractionGeometry.plan(numerator:empty,denominator:empty,parameters:huge))
    }
    func testMixedCompositeScalarPeerUsesActualAConstantKernAtItsOwnSize() throws {
        let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.stixData()),resource:identity.font,mathSHA256:identity.mathSHA256)
        let a = try data.glyph(for:0x1d434), size = try DrawingPoints(14)
        let base = try OpenTypeScriptExtent(bottom:-2,top:10,scalar:false)
        let script = try OpenTypeScriptExtent(bottom:-1,top:4,scalar:true)
        var heights: [Double] = []
        let value = try OpenTypeScriptGeometry.horizontalKern(base:base,script:script,shift:8,upper:true,
            baseKern:{ _ in XCTFail("Composite corner must remain zero"); return nil },
            scriptKern:{ y in
                heights.append(y)
                let query = try FontDesignUnits(y * 1000 / size.value)
                return try data.kern(of:a,corner:.bottomLeft,at:query).map { try data.points($0,at:size).value }
            })
        XCTAssertEqual(a.rawValue,3300); XCTAssertEqual(heights,[-1,2])
        XCTAssertEqual(value,1.204,accuracy:1e-12)
    }
}
