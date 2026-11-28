/// Work accounting for the additive text/macro compiler under construction.
/// This type does not enable a source profile or confer compilation authority.
/// Existing compiler budgets and historical results do not use this ledger.
public struct TextMacroWorkBudget: Sendable {
    public enum Dimension: String, Sendable, Equatable {
        case sourceBytes, tokens, expansionSteps, nodes, depth, referenceMaxExpand
    }

    /// A failed debit is not committed. Earlier successful debits remain visible.
    public struct Failure: Error, Sendable, Equatable {
        public let dimension: Dimension
        public let consumed: Int
        public let remaining: Int
        public let attempted: Int
    }

    public private(set) var sourceBytes = 0
    public private(set) var tokens = 0
    public private(set) var expansionSteps = 0
    public private(set) var nodes = 0
    public private(set) var referenceMaxExpand = 0
    public private(set) var liveDepth = 0
    public private(set) var maximumLiveDepth = 0
    public private(set) var failure: Failure?
    private let limits: EngineBudgets
    public static let pinnedReferenceMaxExpand = 1_000

    public init(limits: EngineBudgets) throws {
        try limits.validate()
        self.limits = limits
    }

    /// Charges before retaining work. The first failed charge is terminal.
    public mutating func charge(_ dimension: Dimension, amount: Int = 1) throws {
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
        case .referenceMaxExpand: (current, limit) = (referenceMaxExpand, Self.pinnedReferenceMaxExpand)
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
    public mutating func leaveFrames(_ amount: Int = 1) throws {
        if let failure { throw failure }
        guard amount >= 0, amount <= liveDepth else {
            throw ContractError.invalid("Unbalanced text/macro frame exit")
        }
        liveDepth -= amount
    }
}
