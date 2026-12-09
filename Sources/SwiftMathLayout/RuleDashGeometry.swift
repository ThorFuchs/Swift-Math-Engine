import SwiftMathModel

/// Numerical work plan only. An actual selected E/A/D recipe supplies dash/gap;
/// this type chooses neither a visual pattern nor any new semantic capability.
struct RuleDashGeometry {
    let extent, dash, period: Double
    let count: Int

    static func plan(extent: Double, dash: Double, gap: Double,
                     maximumOperations: Int) throws -> Self {
        guard extent.isFinite, extent >= 0, dash.isFinite, dash > 0,
              gap.isFinite, gap > 0, maximumOperations >= 0 else {
            throw ContractError.invalid("Invalid finite dash geometry")
        }
        let period = dash + gap
        guard period.isFinite else { throw ContractError.limitExceeded("Nonfinite dash period") }
        if extent == 0 { return .init(extent: extent, dash: dash, period: period, count: 0) }
        // Check the floating count before any Int conversion, reserve or loop.
        // max(1,...) also handles positive subnormal extents whose ratio underflows.
        let proposed = max(1, (extent / period).rounded(.up))
        guard proposed.isFinite, proposed <= Double(maximumOperations), proposed < Double(Int.max) else {
            throw ContractError.limitExceeded("Dash operation budget")
        }
        var count = Int(proposed)
        // Guard a rounded-up exact boundary: never emit an empty terminal rule.
        if Double(count - 1) * period >= extent { count -= 1 }
        return .init(extent: extent, dash: dash, period: period, count: count)
    }

    /// Start/length in drawing points along a line, before its axis placement.
    func segment(_ index: Int) throws -> (start: Double, length: Double) {
        guard index >= 0, index < count else { throw ContractError.invalid("Dash segment index") }
        let start = Double(index) * period
        let length = min(dash, extent - start)
        guard start.isFinite, length.isFinite, start >= 0, length > 0 else {
            throw ContractError.limitExceeded("Invalid finite dash segment")
        }
        return (start, length)
    }
}
