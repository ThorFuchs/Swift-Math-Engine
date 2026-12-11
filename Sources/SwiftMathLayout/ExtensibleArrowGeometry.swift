import SwiftMathModel

/// KaTeX's arrow.ts htmlBuilder with stretchy.ts katexImagesData, in the
/// caller's absolute units, y up. The arrow is centred on the math axis; the
/// arguments sit 2mu above and below it, padded in their own size's em:
/// 0.5em on either side (.x-arrow-pad), or 0.27778em before and 0.55556em
/// after for the {CD} arrows (.cd-arrow-pad), as katex.css sets them on the
/// arguments' own sized spans.
enum ExtensibleArrowGeometry {
    struct Extent { let width, height, depth: Double }
    struct Plan {
        let width: Double
        let upperX, upperBaseline: Double
        let lowerX, lowerBaseline: Double
        let arrowTop, arrowBottom: Double
        let paths: [FeaturePathDrawing]
    }

    private enum Align { case left, right }
    private struct Recipe {
        let paths: [String]
        let minimum: Double
        let viewHeight: Double
        let align: Align?
    }

    private static func recipe(_ arrow: ExtensibleArrow) -> Recipe {
        switch arrow {
        case .xrightarrow: .init(paths: ["rightarrow"], minimum: 1.469, viewHeight: 522, align: .right)
        case .xleftarrow: .init(paths: ["leftarrow"], minimum: 1.469, viewHeight: 522, align: .left)
        case .xRightarrow: .init(paths: ["doublerightarrow"], minimum: 1.526, viewHeight: 560, align: .right)
        case .xLeftarrow: .init(paths: ["doubleleftarrow"], minimum: 1.526, viewHeight: 560, align: .left)
        case .xleftharpoonup: .init(paths: ["leftharpoon"], minimum: 0.888, viewHeight: 522, align: .left)
        case .xleftharpoondown: .init(paths: ["leftharpoondown"], minimum: 0.888, viewHeight: 522, align: .left)
        case .xrightharpoonup: .init(paths: ["rightharpoon"], minimum: 0.888, viewHeight: 522, align: .right)
        case .xrightharpoondown: .init(paths: ["rightharpoondown"], minimum: 0.888, viewHeight: 522, align: .right)
        case .xlongequal: .init(paths: ["longequal"], minimum: 0.888, viewHeight: 334, align: .left)
        case .xtwoheadleftarrow: .init(paths: ["twoheadleftarrow"], minimum: 0.888, viewHeight: 334, align: .left)
        case .xtwoheadrightarrow: .init(paths: ["twoheadrightarrow"], minimum: 0.888, viewHeight: 334, align: .right)
        case .xleftrightarrow: .init(paths: ["leftarrow", "rightarrow"], minimum: 1.75, viewHeight: 522, align: nil)
        case .xLeftrightarrow: .init(paths: ["doubleleftarrow", "doublerightarrow"], minimum: 1.75, viewHeight: 560, align: nil)
        case .xrightleftharpoons: .init(paths: ["leftharpoondownplus", "rightharpoonplus"], minimum: 1.75, viewHeight: 716, align: nil)
        case .xleftrightharpoons: .init(paths: ["leftharpoonplus", "rightharpoondownplus"], minimum: 1.75, viewHeight: 716, align: nil)
        case .xhookleftarrow: .init(paths: ["leftarrow", "righthook"], minimum: 1.08, viewHeight: 522, align: nil)
        case .xhookrightarrow: .init(paths: ["lefthook", "rightarrow"], minimum: 1.08, viewHeight: 522, align: nil)
        case .xmapsto: .init(paths: ["leftmapsto", "rightarrow"], minimum: 1.5, viewHeight: 522, align: nil)
        case .xtofrom: .init(paths: ["leftToFrom", "rightToFrom"], minimum: 1.75, viewHeight: 528, align: nil)
        case .xrightleftarrows: .init(paths: ["baraboveleftarrow", "rightarrowabovebar"], minimum: 1.75, viewHeight: 901, align: nil)
        case .xrightequilibrium: .init(paths: ["baraboveshortleftharpoon", "rightharpoonaboveshortbar"], minimum: 1.75, viewHeight: 716, align: nil)
        case .xleftequilibrium: .init(paths: ["shortbaraboveleftharpoon", "shortrightharpoonabovebar"], minimum: 1.75, viewHeight: 716, align: nil)
        // CD minwidth 2.5pc.
        case .cdrightarrow: .init(paths: ["rightarrow"], minimum: 3.0, viewHeight: 522, align: .right)
        case .cdleftarrow: .init(paths: ["leftarrow"], minimum: 3.0, viewHeight: 522, align: .left)
        case .cdlongequal: .init(paths: ["longequal"], minimum: 3.0, viewHeight: 334, align: .left)
        // A vertical {CD} arrow is a \Big delimiter, never a stretched path.
        case .cduparrow, .cddownarrow, .cdvert: .init(paths: [], minimum: 0, viewHeight: 0, align: nil)
        }
    }

    static func plan(_ arrow: ExtensibleArrow, upper: Extent, lower: Extent?, em: Double, labelEm: Double, axis: Double) throws -> Plan {
        let r = recipe(arrow), gap = 0.111 * em
        guard !r.paths.isEmpty else { throw ContractError.invalid("A vertical diagram arrow has no stretched path") }
        let diagram = arrow.isDiagram
        let before = (diagram ? 0.27778 : 0.5) * labelEm, after = (diagram ? 0.55556 : 0.5) * labelEm
        let width = max(upper.width + before + after, (lower?.width ?? 0) + before + after, r.minimum * em)
        guard width <= 400 * em else {
            throw ContractError.limitExceeded("Extensible arrow exceeds the finite pinned 400em path envelope")
        }
        let height = r.viewHeight / 1000 * em
        let top = axis + height / 2, bottom = axis - height / 2
        // Shift the upper argument up by its depth when the depth would reach the arrow.
        let lift = upper.depth > 0.25 * em || arrow == .xleftequilibrium ? upper.depth : 0
        let upperBaseline = top + gap + lift
        let lowerBaseline = bottom - gap - (lower?.height ?? 0)
        let scale = em / 1000
        let paths: [FeaturePathDrawing]
        if r.paths.count == 1 {
            paths = [.init(name: r.paths[0], scaleX: scale, scaleY: scale,
                           x: r.align == .right ? width - 400 * em : 0, top: top,
                           clip: .init(minX: 0, minY: bottom, maxX: width, maxY: top))]
        } else {
            // halfarrow-left and halfarrow-right: two 50.2% windows.
            paths = [
                .init(name: r.paths[0], scaleX: scale, scaleY: scale, x: 0, top: top,
                      clip: .init(minX: 0, minY: bottom, maxX: 0.502 * width, maxY: top)),
                .init(name: r.paths[1], scaleX: scale, scaleY: scale, x: width - 400 * em, top: top,
                      clip: .init(minX: 0.498 * width, minY: bottom, maxX: width, maxY: top))]
        }
        try FeatureGeometry.finite([width, top, bottom, upperBaseline, lowerBaseline])
        // Each padded argument is centred, its ink after the leading padding.
        return .init(width: width, upperX: (width - upper.width - before - after) / 2 + before, upperBaseline: upperBaseline,
                     lowerX: (width - (lower?.width ?? 0) - before - after) / 2 + before, lowerBaseline: lowerBaseline,
                     arrowTop: top, arrowBottom: bottom, paths: paths)
    }
}

extension Worker {
    func extensibleArrow(_ node: NotationNode, _ arrow: ExtensibleArrow, upper: Box, lower: Box?,
                         style: Style, work: inout FeatureWorkBudget) throws -> Box {
        let em = nominal * style.multiplier
        let plan = try ExtensibleArrowGeometry.plan(arrow,
            upper: .init(width: upper.width, height: upper.height, depth: upper.depth),
            lower: lower.map { .init(width: $0.width, height: $0.height, depth: $0.depth) },
            em: em, labelEm: nominal * style.sup.multiplier, axis: style.parameters.axis * em)
        try work.charge(plan.paths, limit: request.notation.budgets.drawOperations, enforcePartLimit: true)
        try preflightCombination([upper] + (lower.map { [$0] } ?? []), additionalOperations: plan.paths.count * 4)
        var result = Box()
        result.add(Self.argument(upper), x: plan.upperX, y: plan.upperBaseline)
        if let lower { result.add(Self.argument(lower), x: plan.lowerX, y: plan.lowerBaseline) }
        result.height = max(result.height, plan.arrowTop)
        result.depth = max(result.depth, -plan.arrowBottom)
        for path in plan.paths {
            result.primitives.append(.featurePath(path, node.id))
            if let ink = try path.conservativeInk() { result.ink = result.ink.map { $0.union(ink) } ?? ink }
        }
        result.width = plan.width
        result.atom = .relation
        return result
    }

    private static func argument(_ box: Box) -> Box {
        var argument = box
        argument.fragments = nil
        return argument
    }
}
