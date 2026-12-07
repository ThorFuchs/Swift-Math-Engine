import RhoeMathModel
import RhoeMathFontData

extension Worker {
    func preflightFeatureOutput(_ primitives: [Primitive]) throws {
        var operations = request.notation.budgets.drawOperations
        var elements = min(request.notation.budgets.drawOperations, FeatureContract.maximumPathElements)
        for primitive in primitives {
            guard primitive.operationCost <= operations else { throw ContractError.limitExceeded("Feature output operation budget") }
            operations -= primitive.operationCost
            let count: Int
            switch primitive {
            case .glyph: count = 1
            case .rule, .paintedRule: count = 0
            case .polygon(let points, _, _, _): count = points.count + 1
            case .featurePath(let path, _): count = path.elementCount
            case .radical(let shape, let em, let width, let x, let top, _):
                count = try RadicalGeometry.path(shape: shape, width: width, em: em, x: x, top: top).count
            case .operatorPath(let shape, let middle, let em, let x, let top, _):
                count = try OperatorGeometry.path(shape: shape, middle: middle, em: em, x: x, top: top).count
            }
            guard count <= elements else { throw ContractError.limitExceeded("Feature output aggregate element budget") }
            elements -= count
        }
    }
    func decoration(_ node: NotationNode, base: Box, style: Style, scope: BuiltinNameScope,
                    work: inout FeatureWorkBudget) throws -> Box {
        guard let intent = node.decorationIntent, metrics.featureSelection?.admits(intent.kind) == true,
              intent.kind.isPrimary || metrics.context.usesCompatibilityStretchContract else {
            throw unsupported(node, "Unimplemented or unselected finite decoration")
        }
        try requireNonnegativeIntrinsic(base, node: node)
        if !intent.kind.isPrimary {
            return try compatibilityDecoration(node, intent: intent, base: base, style: style, work: &work)
        }
        let em = nominal * style.multiplier
        try FeatureGeometry.finite([base.width, base.height, base.depth, em])
        guard em > 0 else { throw ContractError.limitExceeded("Unrepresentable decoration scale") }
        var result = Box(); result.width = base.width
        result.add(base, x: 0, y: 0)
        let skew = intent.nucleus == .character ? base.featureSkew : 0
        if intent.kind.recipe == .rule {
            let plan = try FeatureGeometry.line(above: intent.kind.placement == .above,
                height: base.height, depth: base.depth, em: em, theta: style.parameters.rule * em)
            if base.width > 0 {
                try preflightCombination([base], additionalOperations: 1)
                result.addRule(x: 0, y: plan.bottom, width: base.width, height: plan.thickness, node: node.id)
            }
            result.height = plan.height; result.depth = plan.depth
        } else if intent.kind.recipe == .fixedAccent && intent.kind != .vec {
            let recipe = try KaTeXFeatureMetrics.accent(intent.kind, alphabet: scope.alphabet)
            guard let glyph = metrics.glyph(recipe.scalar, face: recipe.face) else {
                throw unsupported(node, "Finite accent glyph is absent from exact feature preparation")
            }
            try preflightCombination([base], additionalOperations: 1)
            let m = recipe.metrics
            let x = (base.width - m.advance * em) / 2 + skew
            // makeSpan clamps its accent child's negative depth to zero before
            // makeVList stacks it. The glyph itself keeps its original baseline.
            let y = base.height - min(base.height, style.parameters.xHeight * em) + max(0, m.depth) * em
            result.primitives.append(.glyph(recipe.face, glyph.glyph, em, x, y, node.id))
            result.height = max(base.height, y + max(0, m.height) * em)
            if glyph.inkWidth > 0 && glyph.inkHeight > 0 {
                let ink = Ink(minX: x + glyph.inkX * em, minY: y + glyph.inkY * em,
                    maxX: x + (glyph.inkX + glyph.inkWidth) * em, maxY: y + (glyph.inkY + glyph.inkHeight) * em)
                result.ink = result.ink.map { $0.union(ink) } ?? ink
            }
        } else {
            var paths: [FeaturePathDrawing] = []
            if intent.kind == .overbrace || intent.kind == .underbrace {
                let above = intent.kind == .overbrace, width = max(base.width, 1.6 * em), h = 0.548 * em
                guard width <= 400 * em else { throw unsupported(node, "Brace body exceeds the bounded pinned 400em path envelope") }
                let top = above ? base.height + 0.1 * em + h : -base.depth - 0.1 * em
                let suffix = above ? "" : "under"
                result = Box(); result.width = width; result.atom = .inner
                result.add(base, x: (width - base.width) / 2, y: 0)
                let specs: [(String, Double, Double, Double)] = [
                    ("leftbrace", 0, 0, 0.251 * width),
                    ("midbrace", (width - 400 * em) / 2, 0.25 * width, 0.5 * width),
                    ("rightbrace", width - 400 * em, 0.749 * width, 0.251 * width)]
                for (name, x, clipX, clipWidth) in specs {
                    paths.append(.init(name: name + suffix, scaleX: em / 1000, scaleY: em / 1000,
                        x: x, top: top, clip: .init(minX: clipX, minY: top - h, maxX: clipX + clipWidth, maxY: top)))
                }
                if above { result.height = top } else { result.depth = -top + h }
            } else {
                let name: String, vbWidth: Double, vbHeight: Double, height: Double, width: Double, x: Double, bottom: Double
                if intent.kind == .vec {
                    name = "vec"; vbWidth = 471; vbHeight = 714; height = 0.714 * em; width = 0.471 * em
                    x = (base.width - width) / 2 + skew
                    bottom = base.height - min(base.height, style.parameters.xHeight * em)
                } else {
                    guard let variant = intent.wideVariant, (1...4).contains(variant) else {
                        throw unsupported(node, "Wide decoration lacks exact source-selected variant")
                    }
                    if intent.kind == .widetilde {
                        name = "tilde" + String(variant); vbWidth = [600,1033,2339,2340][variant-1]
                        vbHeight = [260,286,306,312][variant-1]; height = [0.26,0.286,0.30,0.34][variant-1] * em
                    } else {
                        name = intent.kind.rawValue + String(variant); vbWidth = variant == 1 ? 1062 : 2364
                        vbHeight = [239,300,360,420][variant-1]; height = [0.24,0.30,0.30,0.42][variant-1] * em
                    }
                    x = max(0, 2 * skew); width = base.width - x; bottom = base.height
                    guard width >= 0 else { throw unsupported(node, "Wide accent skew exceeds its nonnegative source width") }
                }
                if width > 0 {
                    paths.append(.init(name: name, scaleX: width / vbWidth, scaleY: height / vbHeight,
                        x: x, top: bottom + height,
                        clip: .init(minX: x, minY: bottom, maxX: x + width, maxY: bottom + height)))
                }
                result.height = max(result.height, bottom + height)
            }
            try work.charge(paths, limit: request.notation.budgets.drawOperations,
                            enforcePartLimit: metrics.context.usesCompatibilityStretchContract)
            try preflightCombination([base], additionalOperations: paths.count * 4)
            for path in paths {
                result.primitives.append(.featurePath(path, node.id))
                if let ink = try path.conservativeInk() {
                    result.ink = result.ink.map { $0.union(ink) } ?? ink
                }
            }
        }
        result.fragments = nil; result.isSymbol = false; result.italic = 0
        if intent.kind.recipe != .brace { result.atom = .ordinary }
        if [.fixedAccent, .stretchAccent].contains(intent.kind.recipe) && intent.nucleus == .character {
            result.featureScriptAnchor = .init(width: base.width, height: base.height, depth: base.depth, italic: base.italic)
        }
        return result
    }

    func featureFraction(_ node: NotationNode, numerator: Box, denominator: Box, style: Style) throws -> Box {
        guard let intent = node.generalizedFractionIntent, metrics.featureSelection?.admits(intent.command) == true,
              intent.command.isPrimary || metrics.context.usesCompatibilityStretchContract else {
            throw unsupported(node, "Unimplemented or unselected finite fraction")
        }
        let plan = try FeatureGeometry.fraction(numerator: numerator, denominator: denominator,
                                               intent: intent, nominal: nominal, style: style)
        let target = (style.level == 0 ? 2.390 : (style.level == 3 ? 1.157 : style.level == 2 ? 1.157 : 1.010)) * nominal
        func fence(_ id: String?, side: DelimiterSide) throws -> Box {
            guard let id else { var b = Box(); b.width = 0.12 * nominal * style.multiplier; return b }
            return try featureDelimiter(node, definitionID: id, side: side, style: style, target: target)
        }
        let left = try fence(intent.leftDelimiterID, side: .left)
        // cfrac retains its left null delimiter but the pinned right delimiter
        // is an empty span. It is not the ordinary 0.12em null delimiter.
        let right: Box
        if intent.isContinued { right = Box() }
        else { right = try fence(intent.rightDelimiterID, side: .right) }
        try preflightCombination([left, numerator, denominator, right], additionalOperations: plan.ruleThickness > 0 ? 1 : 0)
        var result = Box(); result.atom = .ordinary
        result.add(left, x: 0, y: 0)
        result.add(numerator, x: left.width + (plan.contentWidth - numerator.width) / 2, y: plan.numeratorShift)
        result.add(denominator, x: left.width + (plan.contentWidth - denominator.width) / 2, y: -plan.denominatorShift)
        result.add(right, x: left.width + plan.contentWidth, y: 0)
        result.width = left.width + plan.contentWidth + right.width
        if intent.isContinued {
            // The invisible numerator strut changes logical extent and gap
            // constraints. It contributes no glyph, rule or painted ink.
            result.height = max(result.height, plan.numeratorShift + plan.numeratorHeight)
            result.depth = max(result.depth, plan.numeratorDepth - plan.numeratorShift)
        }
        if plan.ruleThickness > 0 && plan.contentWidth > 0 {
            result.addRule(x: left.width, y: plan.ruleBottom, width: plan.contentWidth,
                           height: plan.ruleThickness, node: node.id)
        }
        return result
    }

    func braceLabel(_ node: NotationNode, base: Box, lower: Box?, upper: Box?, kind: DecorationKind, style: Style) throws -> Box {
        let above = kind.placement == .above
        guard (above && lower == nil && upper != nil) || (!above && upper == nil && lower != nil) else {
            throw unsupported(node, "Brace label requires the real matching-side child; mixed scripts require nested ownership")
        }
        let label = above ? upper! : lower!, em = nominal * style.multiplier
        let width = max(base.width, label.width)
        var result = Box(); result.atom = .inner; result.width = width
        result.add(base, x: (width - base.width) / 2, y: 0)
        result.add(label, x: (width - label.width) / 2,
                   y: above ? base.height + 0.2 * em + label.depth : -base.depth - 0.2 * em - label.height)
        return result
    }
}
