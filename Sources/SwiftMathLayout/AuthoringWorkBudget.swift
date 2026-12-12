import SwiftMathModel

/// Per-request debit across sibling/nested tables. Children already charged are
/// counted in local primitive costs, never charged again as new decorations.
struct TableDecorationBudget {
    private(set) var used = 0
    let limit: Int
    init(drawOperations: Int) {
        limit = min(drawOperations, AuthoringContract.maximumRequestDecorationOperations)
    }
    var remaining: Int { limit - used }
    mutating func charge(_ count: Int) throws {
        guard count >= 0, count <= remaining else {
            throw ContractError.limitExceeded("Request table decoration budget")
        }
        used += count
    }
}

extension Worker {
    func requireNonnegativeIntrinsic(_ box: Box, node: NotationNode) throws {
        guard box.width.isFinite else { throw ContractError.limitExceeded("Nonfinite intrinsic advance") }
        guard box.width >= 0 else {
            throw unsupported(node, "Net-negative intrinsic child advance is outside bounded authoring stretch")
        }
    }

    /// Check before row/fraction/script/fence copies allocate the combined list.
    /// Scoped to the new context; ordinary signed row/group movement is retained.
    func preflightCombination(_ boxes: [Box], additionalOperations: Int = 0) throws {
        var remaining = request.notation.budgets.drawOperations
        guard additionalOperations >= 0, additionalOperations <= remaining else {
            throw ContractError.limitExceeded("Combined layout primitive budget")
        }
        remaining -= additionalOperations
        for box in boxes {
            for primitive in box.primitives {
                guard primitive.operationCost <= remaining else { throw ContractError.limitExceeded("Combined feature operation budget") }
                remaining -= primitive.operationCost
            }
        }
    }
}
