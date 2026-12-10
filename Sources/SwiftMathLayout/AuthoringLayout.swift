import SwiftMathModel

extension Worker {
    func authoringSpace(_ intent: ExplicitSpaceIntent, node: NotationNode, style: Style) throws -> Box {
        guard metrics.authoringSelection != nil else {
            throw unsupported(node, "Explicit space requires its matching released authoring selection")
        }
        var box = Box()
        switch intent.unit {
        case .mu: box.width = try ExplicitSpaceGeometry.mu(intent.value, nominal: nominal, style: style)
        case .em: box.width = try ExplicitSpaceGeometry.textEm(intent.value, nominal: nominal, style: style)
        }
        box.isGlue = true
        return box
    }
}
