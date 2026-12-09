import SwiftMathModel

/// Only the two pinned finite builtin constructions. This is not an authored
/// overlay node/grammar, font resolver, physical substitute or source expansion.
/// The E bridge dispatches only after authenticating the new typed relation.
enum NegatedRelationGeometry {
    /// mathrel{mathrlap{@not} =}: actual zero-logical-width mark first, then '='.
    static func notEqual(base: Box, mark: Box) throws -> Box {
        guard base.width.isFinite, base.width > 0, mark.width == 0 else {
            throw ContractError.invalid("Finite not-equal recipe requires its real base and zero-logical-width mark")
        }
        var result = Box(); result.width = base.width; result.atom = .relation
        result.add(mark, x: 0, y: 0)
        result.add(base, x: 0, y: 0)
        return result
    }

    /// mathrel{{in} mathllap{/ mskip1mu}}: the lap's right edge is at the
    /// membership advance; its trailing1mu stays inside the zero-width lap.
    static func notElementOf(membership: Box, slash: Box, oneMu: Double) throws -> Box {
        guard membership.width.isFinite, membership.width > 0,
              slash.width.isFinite, slash.width > 0, oneMu.isFinite, oneMu > 0 else {
            throw ContractError.invalid("Finite not-element recipe requires real positive widths and local1mu")
        }
        let x = membership.width - slash.width - oneMu
        guard x.isFinite else { throw ContractError.limitExceeded("Nonfinite not-element lap placement") }
        var result = Box(); result.width = membership.width; result.atom = .relation
        result.add(membership, x: 0, y: 0)
        result.add(slash, x: x, y: 0)
        return result
    }
}
