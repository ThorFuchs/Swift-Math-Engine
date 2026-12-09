import SwiftMathModel

extension Worker {
    func authoringSpace(_ intent: ExplicitSpaceIntent, node: NotationNode, style: Style) throws -> Box {
        guard metrics.context.usesAuthoringContract, metrics.authoringSelection != nil else {
            throw unsupported(node, "Explicit space requires its matching released authoring selection")
        }
        guard !intent.isNegative || metrics.context.usesAuthoringStretchContract || request.profile == .rhoeTeXW24 else {
            throw unsupported(node, "Negative explicit space is reserved and unselected in authoring primary")
        }
        var box = Box()
        switch intent.unit {
        case .mu: box.width = try ExplicitSpaceGeometry.mu(intent.value, nominal: nominal, style: style)
        case .em: box.width = try ExplicitSpaceGeometry.textEm(intent.value, nominal: nominal)
        }
        box.isGlue = true
        return box
    }
}
