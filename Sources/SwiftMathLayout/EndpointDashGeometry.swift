import SwiftMathModel

/// E14.NativeDash.endpoint4pt.v1; numeric plans authenticated by the stretch adapter.
struct EndpointDashGeometry: Sendable {
    let extent, targetDash, actualGap: Double
    let gaps, count: Int

    static func plan(extent: Double, targetDash: Double, maximumOperations: Int,
                     maximumSegmentsPerRule: Int = AuthoringContract.maximumDashSegmentsPerRule) throws -> Self {
        guard extent.isFinite, extent > 0, targetDash.isFinite, targetDash > 0,
              maximumOperations >= 0, maximumSegmentsPerRule >= 0 else {
            throw ContractError.invalid("Invalid endpoint-dash dimensions")
        }
        let allowance = min(maximumOperations, maximumSegmentsPerRule)
        if extent <= targetDash {
            guard allowance >= 1 else { throw ContractError.limitExceeded("Endpoint-dash work") }
            return .init(extent: extent, targetDash: targetDash, actualGap: 0, gaps: 0, count: 1)
        }
        let period = 2 * targetDash
        guard period.isFinite else { throw ContractError.limitExceeded("Nonfinite endpoint-dash period") }
        let proposed = max(1, (extent / period + 0.5).rounded(.down))
        guard proposed.isFinite, proposed < Double(Int.max), allowance > 0,
              proposed <= Double(allowance - 1) else {
            throw ContractError.limitExceeded("Endpoint-dash work")
        }
        let gaps = Int(proposed), count = gaps + 1
        guard count <= allowance else { throw ContractError.limitExceeded("Endpoint-dash work") }
        let actualGap = (extent - Double(gaps) * targetDash) / Double(gaps)
        guard actualGap.isFinite, actualGap > 0, targetDash / 2 > 0 else {
            throw ContractError.limitExceeded("Unrepresentable endpoint-dash dimensions")
        }
        return .init(extent: extent, targetDash: targetDash, actualGap: actualGap, gaps: gaps, count: count)
    }

    func segment(_ index: Int) throws -> (start: Double, length: Double) {
        guard index >= 0, index < count else { throw ContractError.invalid("Endpoint-dash segment index") }
        if gaps == 0 { return (0, extent) }
        let half = targetDash / 2
        let start: Double, length: Double
        if index == 0 { start = 0; length = half }
        else if index == gaps { start = extent - half; length = half }
        else {
            start = half + Double(index) * actualGap + Double(index - 1) * targetDash
            length = targetDash
        }
        guard start.isFinite, length.isFinite, start >= 0, length > 0,
              (start + length).isFinite, start + length <= extent, start + length > start else {
            throw ContractError.limitExceeded("Unrepresentable endpoint-dash segment")
        }
        return (start, length)
    }

    /// All line plans before any segment allocation/emission. Caller subtracts
    /// existing operations/request-level decoration debits. Released shared caps bound the
    /// selected adapter; no per-line allowance may restart the request budget.
    static func preflight(_ extents: [Double], targetDash: Double,
                          maximumStrokes: Int, remainingOperations: Int,
                          solidRectangles: Int = 0, maximumDecorationRectangles: Int = AuthoringContract.maximumTableDecorationOperations,
                          maximumSegmentsPerRule: Int = AuthoringContract.maximumDashSegmentsPerRule) throws -> [Self] {
        guard maximumStrokes >= 0, remainingOperations >= 0,
              solidRectangles >= 0, maximumDecorationRectangles >= 0,
              solidRectangles <= maximumStrokes,
              extents.count <= maximumStrokes - solidRectangles,
              solidRectangles <= min(remainingOperations, maximumDecorationRectangles),
              extents.count <= min(remainingOperations, maximumDecorationRectangles) - solidRectangles else {
            throw ContractError.limitExceeded("Aggregate endpoint-dash work")
        }
        guard extents.allSatisfy({ $0.isFinite && $0 > 0 }) else {
            throw ContractError.invalid("Invalid endpoint-dash extent")
        }
        var plans: [Self] = [], remaining = min(remainingOperations, maximumDecorationRectangles) - solidRectangles
        plans.reserveCapacity(extents.count) // Bounded logical records, not segments.
        for extent in extents {
            let plan = try Self.plan(extent: extent, targetDash: targetDash, maximumOperations: remaining,
                                     maximumSegmentsPerRule: maximumSegmentsPerRule)
            remaining -= plan.count
            plans.append(plan)
        }
        return plans
    }
}
