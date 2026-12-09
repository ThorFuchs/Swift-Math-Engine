import SwiftMathModel

/// Exact finite stretchy.ts/CSS recipes. All public geometry is in drawing
/// points, Y-up; the portable SVG commands are mapped once by FeaturePathDrawing.
/// Logical extent, clipped conservative ink and the original body stay separate.
enum CompatibilityStretchGeometry {
    struct Plan {
        let width, height, depth: Double
        let paths: [FeaturePathDrawing]
    }

    private struct Recipe {
        let paths: [String]
        let minimum, height: Double
        let rightAligned: Bool
    }

    private static func recipe(_ kind: DecorationKind) throws -> Recipe {
        switch kind {
        case .overrightarrow, .underrightarrow:
            .init(paths: ["rightarrow"], minimum: 0.888, height: 0.522, rightAligned: true)
        case .overleftarrow, .underleftarrow:
            .init(paths: ["leftarrow"], minimum: 0.888, height: 0.522, rightAligned: false)
        case .Overrightarrow:
            .init(paths: ["doublerightarrow"], minimum: 0.888, height: 0.560, rightAligned: true)
        case .overleftharpoon:
            .init(paths: ["leftharpoon"], minimum: 0.888, height: 0.522, rightAligned: false)
        case .overrightharpoon:
            .init(paths: ["rightharpoon"], minimum: 0.888, height: 0.522, rightAligned: true)
        case .overleftrightarrow, .underleftrightarrow:
            .init(paths: ["leftarrow", "rightarrow"], minimum: 0.888, height: 0.522, rightAligned: false)
        case .overgroup:
            .init(paths: ["leftgroup", "rightgroup"], minimum: 0.888, height: 0.342, rightAligned: false)
        case .undergroup:
            .init(paths: ["leftgroupunder", "rightgroupunder"], minimum: 0.888, height: 0.342, rightAligned: false)
        case .overlinesegment, .underlinesegment:
            .init(paths: ["leftlinesegment", "rightlinesegment"], minimum: 0.888, height: 0.522, rightAligned: false)
        case .overbracket:
            .init(paths: ["leftbracketover", "rightbracketover"], minimum: 1.6, height: 0.440, rightAligned: false)
        case .underbracket:
            .init(paths: ["leftbracketunder", "rightbracketunder"], minimum: 1.6, height: 0.410, rightAligned: false)
        default:
            throw ContractError.invalid("No selected compatibility stretch recipe")
        }
    }

    static func plan(_ intent: DecorationIntent, width: Double, height: Double,
                     depth: Double, em: Double) throws -> Plan {
        try FeatureGeometry.finite([width, height, depth, em, 400 * em])
        guard width >= 0, em > 0, !intent.kind.isPrimary else {
            throw ContractError.invalid("Invalid finite compatibility stretch input")
        }
        let above = intent.kind.placement == .above
        if intent.kind == .utilde {
            guard let variant = intent.wideVariant, (1...4).contains(variant) else {
                throw ContractError.invalid("Utilde requires exact original source cardinality")
            }
            let viewWidth = [600.0, 1033, 2339, 2340][variant - 1]
            let viewHeight = [260.0, 286, 306, 312][variant - 1]
            let h = [0.26, 0.286, 0.30, 0.34][variant - 1] * em
            let top = -depth - 0.12 * em
            let paths: [FeaturePathDrawing] = width == 0 ? [] : [
                .init(name: "tilde" + String(variant), scaleX: width / viewWidth,
                      scaleY: h / viewHeight, x: 0, top: top,
                      clip: .init(minX: 0, minY: top - h, maxX: width, maxY: top))]
            try FeatureGeometry.finite([top, top - h])
            return .init(width: width, height: height, depth: max(depth, -top + h), paths: paths)
        }
        let r = try recipe(intent.kind)
        let w = max(width, r.minimum * em), h = r.height * em
        guard w <= 400 * em else {
            throw ContractError.limitExceeded("Stretch body exceeds the finite pinned 400em path envelope")
        }
        let gap = intent.kind.recipe == .brace ? 0.1 * em : 0
        let top = above ? height + gap + h : -depth - gap
        try FeatureGeometry.finite([w, h, top, top - h])
        let paths: [FeaturePathDrawing]
        if r.paths.count == 1 {
            paths = [.init(name: r.paths[0], scaleX: em / 1000, scaleY: em / 1000,
                           x: r.rightAligned ? w - 400 * em : 0, top: top,
                           clip: .init(minX: 0, minY: top - h, maxX: w, maxY: top))]
        } else {
            // Pinned CSS has two 50.2% windows. The 0.4% overlap preserves
            // shafts without distorting arrowheads, corners or group outlines.
            paths = [
                .init(name: r.paths[0], scaleX: em / 1000, scaleY: em / 1000,
                      x: 0, top: top,
                      clip: .init(minX: 0, minY: top - h, maxX: 0.502 * w, maxY: top)),
                .init(name: r.paths[1], scaleX: em / 1000, scaleY: em / 1000,
                      x: w - 400 * em, top: top,
                      clip: .init(minX: 0.498 * w, minY: top - h, maxX: w, maxY: top))]
        }
        return .init(width: w, height: above ? max(height, top) : height,
                     depth: above ? depth : max(depth, -top + h), paths: paths)
    }
}

extension Worker {
    func compatibilityDecoration(_ node: NotationNode, intent: DecorationIntent, base: Box,
                                 style: Style, work: inout FeatureWorkBudget) throws -> Box {
        guard metrics.context.usesCompatibilityStretchContract,
              metrics.featureSelection?.tier == .stretch,
              metrics.featureSelection?.admits(intent.kind) == true else {
            throw unsupported(node, "Stretch decoration requires its exact compatibility context")
        }
        let plan = try CompatibilityStretchGeometry.plan(intent, width: base.width,
            height: base.height, depth: base.depth, em: nominal * style.multiplier)
        try work.charge(plan.paths, limit: request.notation.budgets.drawOperations, enforcePartLimit: true)
        try preflightCombination([base], additionalOperations: plan.paths.count * 4)
        var result = Box()
        result.width = plan.width
        result.atom = intent.kind.recipe == .brace ? .inner : .ordinary
        result.add(base, x: (plan.width - base.width) / 2, y: 0)
        result.height = plan.height
        result.depth = plan.depth
        for path in plan.paths {
            result.primitives.append(.featurePath(path, node.id))
            if let ink = try path.conservativeInk() {
                result.ink = result.ink.map { $0.union(ink) } ?? ink
            }
        }
        // Only the upper accent builder attaches ordinary side scripts to
        // its character nucleus. Lower accents use their full decorated box.
        if intent.kind.placement == .above, intent.kind.recipe == .stretchAccent,
           intent.nucleus == .character {
            result.featureScriptAnchor = .init(width: base.width, height: base.height,
                depth: base.depth, italic: base.italic)
        }
        return result
    }
}
