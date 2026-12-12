/// Work accounting for the additive text/macro compiler under construction.
/// This type does not enable a source profile or confer compilation authority.
/// Existing compiler budgets and historical results do not use this ledger.
package struct TextMacroWorkBudget: Sendable {
    package enum Dimension: String, Sendable, Equatable {
        case sourceBytes, tokens, expansionSteps, nodes, depth, referenceMaxExpand
    }

    /// A failed debit is not committed. Earlier successful debits remain visible.
    package struct Failure: Error, Sendable, Equatable {
        package let dimension: Dimension
        package let consumed: Int
        package let remaining: Int
        package let attempted: Int
    }

    package private(set) var sourceBytes = 0
    package private(set) var tokens = 0
    package private(set) var expansionSteps = 0
    package private(set) var nodes = 0
    package private(set) var referenceMaxExpand = 0
    package private(set) var liveDepth = 0
    package private(set) var maximumLiveDepth = 0
    package private(set) var failure: Failure?
    private let limits: EngineBudgets
    /// KaTeX's default maxExpand.
    package static let pinnedReferenceMaxExpand = 1_000
    /// KaTeX's maxExpand: the most macro expansions; nil leaves them to the
    /// expansionSteps budget alone.
    package let maxExpand: Int?

    package init(limits: EngineBudgets, maxExpand: Int? = pinnedReferenceMaxExpand) throws {
        try limits.validate()
        guard (maxExpand ?? 0) >= 0 else { throw ContractError.invalid("maxExpand must not be negative") }
        self.limits = limits; self.maxExpand = maxExpand
    }

    /// Charges before retaining work. The first failed charge is terminal.
    package mutating func charge(_ dimension: Dimension, amount: Int = 1) throws {
        if let failure { throw failure }
        guard amount >= 0 else { throw ContractError.invalid("Negative text/macro work charge") }
        let current: Int
        let limit: Int
        switch dimension {
        case .sourceBytes: (current, limit) = (sourceBytes, limits.sourceBytes)
        case .tokens: (current, limit) = (tokens, limits.tokens)
        case .expansionSteps: (current, limit) = (expansionSteps, limits.expansionSteps)
        case .nodes: (current, limit) = (nodes, limits.nodes)
        case .depth: (current, limit) = (liveDepth, limits.depth)
        case .referenceMaxExpand: (current, limit) = (referenceMaxExpand, maxExpand ?? Int.max)
        }
        // Subtraction avoids overflow in current + amount, including Int.max.
        guard amount <= limit - current else {
            let failed = Failure(dimension: dimension, consumed: current,
                                 remaining: limit - current, attempted: amount)
            failure = failed
            throw failed
        }
        let next = current + amount
        switch dimension {
        case .sourceBytes: sourceBytes = next
        case .tokens: tokens = next
        case .expansionSteps: expansionSteps = next
        case .nodes: nodes = next
        case .depth: liveDepth = next; maximumLiveDepth = max(maximumLiveDepth, next)
        case .referenceMaxExpand: referenceMaxExpand = next
        }
    }

    /// Only live parser frames leave; cumulative token and expansion work is never refunded.
    package mutating func leaveFrames(_ amount: Int = 1) throws {
        if let failure { throw failure }
        guard amount >= 0, amount <= liveDepth else {
            throw ContractError.invalid("Unbalanced text/macro frame exit")
        }
        liveDepth -= amount
    }
}
