import Testing
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources
@testable import SwiftMathLayout

struct OpenTypeW25LineDecorationGeometryTests {
    @Test func matchingRulesRetainGapThicknessExtraAndOriginalBodyBaseline() throws {
        let body = try OpenTypeStructuralExtent(advance:12,bottom:-3,top:7)
        let above = try OpenTypeLineParameters(placement:.above,gap:2,thickness:1,extra:3)
        let over = try OpenTypeLineDecorationGeometry.plan(kind:.overline,body:body,parameters:above)
        #expect(over.ruleBottom == 9 && over.ruleThickness == 1 && over.ruleWidth == 12)
        #expect(over.logicalTop == 13 && over.logicalBottom == -3 && over.paintsRule)
        let below = try OpenTypeLineParameters(placement:.below,gap:2,thickness:1,extra:3)
        let under = try OpenTypeLineDecorationGeometry.plan(kind:.underline,body:body,parameters:below)
        #expect(under.ruleBottom == -6 && under.logicalBottom == -9 && under.logicalTop == 7)
    }

    @Test func emptyAndNestedRulesRetainLogicalExtentWithoutInventingInk() throws {
        let empty = try OpenTypeStructuralExtent(advance:0,bottom:0,top:0)
        let p = try OpenTypeLineParameters(placement:.above,gap:2,thickness:1,extra:3)
        let first = try OpenTypeLineDecorationGeometry.plan(kind:.overline,body:empty,parameters:p)
        #expect(!first.paintsRule && first.ruleWidth == 0 && first.logicalTop == 6)
        let child = try OpenTypeStructuralExtent(advance:0,bottom:first.logicalBottom,top:first.logicalTop)
        let second = try OpenTypeLineDecorationGeometry.plan(kind:.overline,body:child,parameters:p)
        #expect(!second.paintsRule && second.logicalTop == 12)
    }

    @Test func realFontUsesSeparateOverAndUnderConstantsAtActualLocalSizes() throws {
        let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.mathData(.stixTwo)),
            resource:identity.font,mathSHA256:identity.mathSHA256)
        let body = try OpenTypeStructuralExtent(advance:12,bottom:-3,top:7)
        for size in [11.0,14,20] { for placement in [DecorationPlacement.above,.below] {
            let points = try DrawingPoints(size)
            let p = try OpenTypeLineParameters(data:data,size:points,placement:placement)
            let g = try OpenTypeLineDecorationGeometry.plan(kind:placement == .above ? .overline:.underline,body:body,parameters:p)
            let field: OpenTypeFontData.LengthField = placement == .above ? .overbarRuleThickness:.underbarRuleThickness
            #expect(g.ruleThickness == (try data.points(data.length(field),at:points).value))
            #expect(g.ruleWidth == body.advance && g.logicalTop >= body.top && g.logicalBottom <= body.bottom)
        } }
    }

    @Test func wrongRecipeSideAndUnrepresentableThicknessRefuse() throws {
        let body = try OpenTypeStructuralExtent(advance:12,bottom:-3,top:7)
        let p = try OpenTypeLineParameters(placement:.above,gap:2,thickness:1,extra:3)
        for kind in [DecorationKind.overlinesegment,.underlinesegment,.hat,.overrightarrow,.overbrace,.underline] {
            #expect(throws:(any Error).self) { try OpenTypeLineDecorationGeometry.plan(kind:kind,body:body,parameters:p) }
        }
        #expect(throws:(any Error).self) { try OpenTypeLineParameters(placement:.above,gap:2,thickness:0,extra:3) }
        let tiny = try OpenTypeLineParameters(placement:.above,gap:0,thickness:Double.leastNonzeroMagnitude,extra:0)
        #expect(throws:(any Error).self) { try OpenTypeLineDecorationGeometry.plan(kind:.overline,body:body,parameters:tiny) }
        #expect(try OpenTypeLineDecorationGeometry.plan(kind:.overline,body:body,parameters:p).paintsRule)
    }
}
