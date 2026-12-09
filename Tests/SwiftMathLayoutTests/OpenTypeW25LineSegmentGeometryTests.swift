import Testing
import SwiftMathModel
@testable import SwiftMathLayout

struct OpenTypeW25LineSegmentGeometryTests {
    @Test func onePolygonRetainsBothTerminalsAndTheSourceMinimumSpan() throws {
        let body = try OpenTypeStructuralExtent(advance:12,bottom:-3,top:7)
        let p = try OpenTypeLineParameters(placement:.above,gap:2,thickness:1,extra:3)
        let g = try OpenTypeLineSegmentGeometry.plan(kind:.overlinesegment,body:body,localSize:.init(20),axis:5,parameters:p)
        #expect(g.vertices.count == 12)
        #expect(abs(g.advance-17.76) < 1e-12 && abs(g.bodyX-2.88) < 1e-12)
        #expect(g.logicalTop == 17 && g.logicalBottom == -3)
        var twiceArea = 0.0
        for i in g.vertices.indices {
            let a = g.vertices[i], b = g.vertices[(i+1)%g.vertices.count]
            twiceArea += a.x.value*b.y.value-b.x.value*a.y.value
        }
        // Independent union area: full horizontal rule plus the two terminal
        // portions outside it. One path paints the intersections exactly once.
        #expect(abs(twiceArea/2-(g.advance+8)) < 1e-12)
    }

    @Test func underSegmentAndEmptyBaseKeepRealLogicalFrame() throws {
        let body = try OpenTypeStructuralExtent(advance:0,bottom:-3,top:7)
        let p = try OpenTypeLineParameters(placement:.below,gap:2,thickness:1,extra:3)
        let g = try OpenTypeLineSegmentGeometry.plan(kind:.underlinesegment,body:body,localSize:.init(20),axis:5,parameters:p)
        #expect(g.advance > 0 && g.bodyX == g.advance/2)
        #expect(g.logicalBottom == -13 && g.logicalTop == 7)
        #expect(g.vertices.map(\.y.value).max() == -5 && g.vertices.map(\.y.value).min() == -10)
    }

    @Test func wrongRecipeSideAndUnrepresentableTerminalRefuse() throws {
        let body = try OpenTypeStructuralExtent(advance:12,bottom:-3,top:7)
        let p = try OpenTypeLineParameters(placement:.above,gap:2,thickness:1,extra:3)
        for kind in [DecorationKind.overline,.underline,.hat,.underlinesegment] {
            #expect(throws:(any Error).self) {
                try OpenTypeLineSegmentGeometry.plan(kind:kind,body:body,localSize:.init(20),axis:5,parameters:p)
            }
        }
        let tiny = try OpenTypeLineParameters(placement:.above,gap:2,thickness:Double.leastNonzeroMagnitude,extra:3)
        #expect(throws:(any Error).self) {
            try OpenTypeLineSegmentGeometry.plan(kind:.overlinesegment,body:body,localSize:.init(20),axis:5,parameters:tiny)
        }
    }
}
