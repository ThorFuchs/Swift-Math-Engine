import SwiftMathModel
import SwiftMathFontData

/// Explicit native end-capped segment, distinct from an over/underline rule.
/// The source's finite minimum span is retained; weight/clearance/terminal span
/// derive from the actual selected MATH font. No Unicode/glyph/SVG is invented.
enum OpenTypeLineSegmentGeometry {
    static let policy = "W25.C.math-rule-terminal-segment.v1"
    struct Plan {
        let advance, bodyX, logicalBottom, logicalTop: Double
        /// One closed polygon avoids painting terminal intersections twice.
        let vertices: [MathPoint]
    }

    static func plan(kind: DecorationKind, body: OpenTypeStructuralExtent,
                     localSize: DrawingPoints, axis: Double, parameters p: OpenTypeLineParameters) throws -> Plan {
        guard kind == .overlinesegment || kind == .underlinesegment, kind.placement == p.placement,
              localSize.value > 0, localSize.value <= 4096, axis.isFinite else {
            throw OpenTypeDecodeFailure.unsupported("Segment requires its exact side and selected native MATH parameters")
        }
        let width = max(body.advance,0.888*localSize.value)
        let terminal = max(4*p.thickness,abs(axis))
        let bottom = p.placement == .above ? body.top+p.gap : body.bottom-p.gap-terminal
        let top = bottom+terminal
        let ruleBottom = bottom+(terminal-p.thickness)/2, ruleTop = ruleBottom+p.thickness
        let rightInner = width-p.thickness
        guard [width,terminal,bottom,top,ruleBottom,ruleTop,rightInner].allSatisfy(\.isFinite),
              width > 2*p.thickness, terminal > p.thickness, top > bottom, ruleTop > ruleBottom,
              ruleBottom > bottom, top > ruleTop else {
            throw ContractError.limitExceeded("Unrepresentable native terminal segment")
        }
        let coordinates: [(Double,Double)] = [
            (0,bottom),(p.thickness,bottom),(p.thickness,ruleBottom),(rightInner,ruleBottom),
            (rightInner,bottom),(width,bottom),(width,top),(rightInner,top),
            (rightInner,ruleTop),(p.thickness,ruleTop),(p.thickness,top),(0,top)]
        let vertices = try coordinates.map { try MathPoint(x:DrawingPoints($0.0),y:DrawingPoints($0.1)) }
        let logicalTop = p.placement == .above ? top+p.extra : body.top
        let logicalBottom = p.placement == .below ? bottom-p.extra : body.bottom
        guard logicalTop.isFinite, logicalBottom.isFinite else { throw ContractError.limitExceeded("Segment logical extent overflow") }
        return .init(advance:width,bodyX:(width-body.advance)/2,logicalBottom:logicalBottom,
            logicalTop:logicalTop,vertices:vertices)
    }
}
