import Testing
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources
@testable import SwiftMathLayout

/// Raw-font and point-vector controls; no source/native preparation is implied.
struct OpenTypeW25BarlessFractionGeometryTests {
    @Test func asymmetricStackClearsInkAndCentersActualAdvancesInsidePadding() throws {
        let n = try OpenTypeFractionExtent(advance:8,bottom:-5,top:3)
        let d = try OpenTypeFractionExtent(advance:12,bottom:-2,top:17)
        let p = try OpenTypeStackParameters(topShift:4,bottomShift:6,gap:8)
        let g = try OpenTypeBarlessFractionGeometry.plan(numerator:n,denominator:d,parameters:p,leftPadding:2,rightPadding:3)
        #expect(g.numeratorRise == 14 && g.denominatorDrop == 16)
        #expect((n.bottom+g.numeratorRise)-(d.top-g.denominatorDrop) == 8)
        #expect(g.advance == 17 && g.numeratorX == 4 && g.denominatorX == 2)
        #expect(g.logicalTop == 17 && g.logicalBottom == -18)
    }

    @Test func sufficientGapKeepsFontShiftsAndZeroInkKeepsPaddingAndLogicalExtent() throws {
        let empty = try OpenTypeFractionExtent(advance:0,bottom:0,top:0)
        let p = try OpenTypeStackParameters(topShift:12,bottomShift:8,gap:5)
        let g = try OpenTypeBarlessFractionGeometry.plan(numerator:empty,denominator:empty,parameters:p,leftPadding:2.4,rightPadding:2.4)
        #expect(g.advance == 4.8 && g.numeratorX == 2.4 && g.denominatorX == 2.4)
        #expect(g.numeratorRise == 12 && g.denominatorDrop == 8)
        #expect(g.logicalTop == 12 && g.logicalBottom == -8)
        let nested = try OpenTypeFractionExtent(advance:g.advance,bottom:g.logicalBottom,top:g.logicalTop)
        let outer = try OpenTypeBarlessFractionGeometry.plan(numerator:nested,denominator:empty,parameters:p,leftPadding:0,rightPadding:0)
        #expect(outer.advance == 4.8 && outer.logicalTop > g.logicalTop)
        #expect((nested.bottom+outer.numeratorRise)-(empty.top-outer.denominatorDrop) >= p.gap)
    }

    @Test func realTextAndDisplayStacksUseTheirActualTypedConstantsAtEachSize() throws {
        let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.mathData(.stixTwo)),
            resource:identity.font,mathSHA256:identity.mathSHA256)
        let n = try OpenTypeFractionExtent(advance:8,bottom:-3,top:7)
        let d = try OpenTypeFractionExtent(advance:11,bottom:-2,top:8)
        for display in [false,true] { for size in [11.0,14,20] {
            let points = try DrawingPoints(size)
            let p = try OpenTypeStackParameters(data:data,size:points,display:display)
            #expect(p.topShift == (try data.points(data.length(display ? .stackTopDisplayStyleShiftUp:.stackTopShiftUp),at:points).value))
            #expect(p.bottomShift == (try data.points(data.length(display ? .stackBottomDisplayStyleShiftDown:.stackBottomShiftDown),at:points).value))
            let g = try OpenTypeBarlessFractionGeometry.plan(numerator:n,denominator:d,parameters:p,leftPadding:0,rightPadding:0)
            #expect((n.bottom+g.numeratorRise)-(d.top-g.denominatorDrop) >= p.gap)
            #expect(g.numeratorRise >= p.topShift && g.denominatorDrop >= p.bottomShift)
        } }
    }

    @Test func invalidPaddingConstantsAndOverflowRefuseThenNormalStackRecovers() throws {
        let empty = try OpenTypeFractionExtent(advance:0,bottom:0,top:0)
        let p = try OpenTypeStackParameters(topShift:4,bottomShift:5,gap:6)
        for padding in [-1.0,Double.infinity,Double.nan] {
            #expect(throws:(any Error).self) {
                try OpenTypeBarlessFractionGeometry.plan(numerator:empty,denominator:empty,parameters:p,leftPadding:padding,rightPadding:0)
            }
        }
        #expect(throws:(any Error).self) { try OpenTypeStackParameters(topShift:-1,bottomShift:1,gap:1) }
        let huge = try OpenTypeFractionExtent(advance:1,bottom:-Double.greatestFiniteMagnitude,top:Double.greatestFiniteMagnitude)
        #expect(throws:(any Error).self) {
            try OpenTypeBarlessFractionGeometry.plan(numerator:huge,denominator:huge,parameters:p,leftPadding:0,rightPadding:0)
        }
        #expect(try OpenTypeBarlessFractionGeometry.plan(numerator:empty,denominator:empty,parameters:p,leftPadding:0,rightPadding:0).advance == 0)
    }
}
