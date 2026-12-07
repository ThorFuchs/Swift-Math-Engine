import RhoeMathModel

extension Worker {
    /// KaTeX's horizontal arrow shape is the existing bounded vector recipe;
    /// labels determine its width and sit above/below the shared math axis.
    func labelledArrow(_ node: NotationNode, arrow: StretchArrowIntent, upper: Box, lower: Box?,
                       style: Style, work: inout FeatureWorkBudget) throws -> Box {
        guard metrics.context.usesCompatibilityStretchContract else {
            throw unsupported(node, "Labelled arrows require the compatibility stretch context")
        }
        let em = nominal * style.multiplier
        let width = max(1.469 * em, upper.width + 0.6 * em, (lower?.width ?? 0) + 0.6 * em)
        let height = 0.522 * em
        let axis = style.parameters.axis * em
        let kind: DecorationKind = arrow.command == .right ? .overrightarrow : .overleftarrow
        let plan = try CompatibilityStretchGeometry.plan(.init(kind: kind, nucleus: .composite),
            width: width, height: axis - height / 2, depth: 0, em: em)
        try work.charge(plan.paths, limit: request.notation.budgets.drawOperations, enforcePartLimit: true)
        try preflightCombination([upper] + (lower.map { [$0] } ?? []), additionalOperations: plan.paths.count * 4)
        var result = Box(); result.width = plan.width; result.atom = .relation
        for path in plan.paths {
            result.primitives.append(.featurePath(path, node.id))
            result.height = max(result.height, path.clip.maxY)
            result.depth = max(result.depth, -path.clip.minY)
            if let ink = try path.conservativeInk() { result.ink = result.ink.map { $0.union(ink) } ?? ink }
        }
        var upperY = axis + height / 2 + 0.111 * em
        if upper.depth > 0.25 * em { upperY += upper.depth }
        result.add(upper, x: (plan.width - upper.width) / 2, y: upperY)
        if let lower {
            let lowerY = axis - height / 2 - 0.111 * em - lower.height
            result.add(lower, x: (plan.width - lower.width) / 2, y: lowerY)
        }
        return result
    }
}
