import RhoeMathModel

/// Finite policy over E's original logical environment intent. The shared table
/// geometry measures actual child boxes; source parsing/provenance stays B/E-owned.
enum CompatibilityDisplayLayout {
    struct Policy {
        let hasInterpairGap: Bool
        let addsJot: Bool
    }
    static func policy(_ environment: TableEnvironment) throws -> Policy {
        switch environment {
        case .alignStar, .split: .init(hasInterpairGap: true, addsJot: true)
        case .alignatStar, .gatherStar: .init(hasInterpairGap: false, addsJot: true)
        case .equationStar: .init(hasInterpairGap: false, addsJot: false)
        default: throw ContractError.invalid("Not a selected display environment")
        }
    }
}

extension Worker {
    func compatibilityDisplayPolicy(_ node: NotationNode, intent: TableIntent) throws -> CompatibilityDisplayLayout.Policy? {
        guard intent.environment.isDisplayEnvironment else { return nil }
        guard metrics.context.usesCompatibilityDisplayContract,
              metrics.featureSelection?.tier == .stretch,
              request.notation.draft.mode == .display,
              (intent.displayProvenance != nil || intent.standaloneTag == true) else {
            throw unsupported(node, "Display environment requires the exact display context, request mode and original provenance")
        }
        return try CompatibilityDisplayLayout.policy(intent.environment)
    }
}
