import SwiftMathModel

/// Point-space native stack geometry. The authenticated MATH full extent owns
/// advance; actual mark ink owns vertical clearance and visible bounds.
enum OpenTypeHorizontalDecorationGeometry {
    struct Plan {
        let advance, bodyX, markX, baseline, logicalBottom, logicalTop: Double
    }
    static func plan(body: OpenTypeStructuralExtent, markExtent: Double, markBottom: Double, markTop: Double,
                     gap: Double, placement: DecorationPlacement) throws -> Plan {
        guard [markExtent,markBottom,markTop,gap].allSatisfy(\.isFinite), markExtent > 0,
              markTop > markBottom, gap >= 0 else { throw ContractError.invalid("Invalid native horizontal decoration extent") }
        let advance = max(body.advance,markExtent)
        let bodyX = (advance-body.advance)/2, markX = (advance-markExtent)/2
        let baseline = placement == .above ? body.top+gap-markBottom:body.bottom-gap-markTop
        let bottom = min(body.bottom,baseline+markBottom), top = max(body.top,baseline+markTop)
        guard [advance,bodyX,markX,baseline,bottom,top].allSatisfy(\.isFinite) else {
            throw ContractError.limitExceeded("Unrepresentable native horizontal decoration geometry")
        }
        return .init(advance:advance,bodyX:bodyX,markX:markX,baseline:baseline,logicalBottom:bottom,logicalTop:top)
    }
}
