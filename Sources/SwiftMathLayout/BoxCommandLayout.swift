import SwiftMathModel

extension Worker {
    /// KaTeX's phantom.js, smash.js, lap.js and enclose.ts htmlBuilders over the laid-out body.
    func boxCommand(_ intent: BoxIntent, body: Box, style: Style, node: NodeID) throws -> Box {
        let em = nominal * style.multiplier
        switch intent {
        case .phantom:
            // makeFragment: invisible, and its atoms stay in the enclosing math list.
            return Self.invisible(body)
        case .horizontalPhantom:
            var box = Self.atomic(Self.invisible(body)); box.height = 0; box.depth = 0
            return box
        case .verticalPhantom:
            var box = Self.atomic(Self.invisible(body)); box.width = 0
            return box
        case .smash(let height, let depth):
            var box = Self.atomic(body)
            if height { box.height = 0 }
            if depth { box.depth = 0 }
            return box
        case .lap(let alignment):
            let shift = switch alignment {
            case .left: -body.width
            case .center: -body.width / 2
            case .right: 0.0
            }
            var box = Box()
            box.add(Self.atomic(body), x: shift, y: 0)
            box.width = 0
            return box
        case .framed(let background, let ruled, let border):
            return framed(body, background: background?.paint, ruled: ruled, border: border, em: em, node: node)
        case .enclosed(let notation, let characterBox):
            let text = style.textUnits
            let plan = EncloseGeometry.plan(notation, characterBox: characterBox, body: body.width,
                height: body.height, depth: body.depth, em: em, xHeight: style.parameters.xHeight * em,
                rule: settings.rule(style.parameters.rule * em, em: em), lineWeight: 0.06 * nominal,
                clearance: 0.35 * text.parameters.xHeight * text.multiplier * nominal)
            var box = Box()
            box.add(Self.atomic(body), x: plan.bodyX, y: 0)
            for rule in plan.rules { box.addRule(x: rule.x, y: rule.y, width: rule.width, height: rule.height, node: node) }
            for polygon in plan.polygons {
                box.primitives.append(.polygon(polygon.flatMap { [$0.x, $0.y] }, node))
                let xs = polygon.map(\.x), ys = polygon.map(\.y)
                guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { continue }
                let bounds = Ink(minX: minX, minY: minY, maxX: maxX, maxY: maxY)
                box.ink = box.ink.map { $0.union(bounds) } ?? bounds
            }
            box.width = plan.width; box.height = plan.height; box.depth = plan.depth
            return Self.atomic(box)
        case .raised(let length):
            return shifted(body, up: try FeatureGeometry.lengthPoints(length, nominal: nominal, style: style, settings: settings))
        case .verticallyCentered:
            // vcenter.ts: half the difference of height and depth about the axis.
            let axis = style.parameters.axis * em
            return shifted(body, up: -0.5 * ((body.height - axis) - (body.depth + axis)))
        case .shadowed(let atomClass):
            // pmb.ts: CSS text-shadow 0.02em 0.01em, a copy right and below.
            var box = Box()
            box.add(Self.atomic(body), x: 0.02 * em, y: -0.01 * em)
            box.add(Self.atomic(body), x: 0, y: 0)
            box.width = body.width; box.height = body.height; box.depth = body.depth
            var result = Self.atomic(box); result.atom = atomClass
            return result
        case .reflected:
            // reflectbox.ts: CSS scaleX(-1) about the body's own box.
            var box = Self.atomic(body)
            box.primitives = Primitive.mirrored(box.primitives, about: box.width / 2)
            box.ink = box.ink.map { Ink(minX: box.width - $0.maxX, minY: $0.minY, maxX: box.width - $0.minX, maxY: $0.maxY) }
            return box
        }
    }

    /// makeVList with a shift: the body moved up, its measures with it.
    private func shifted(_ body: Box, up: Double) -> Box {
        var box = Box()
        box.add(Self.atomic(body), x: 0, y: up)
        box.width = body.width; box.height = body.height + up; box.depth = body.depth - up
        return Self.atomic(box)
    }

    /// enclose.ts: the body padded by fboxsep (0.3em) on every side, plus the
    /// fboxrule (0.04em) above and below when ruled; the background fills the
    /// whole box under the body and the rule runs inside its edge.
    private func framed(_ body: Box, background: DisplayColor?, ruled: Bool, border: MathColor?,
                        em: Double, node: NodeID) -> Box {
        // A rule is at least minRuleThickness thick, as enclose.ts's max().
        let sep = 0.3 * em, rule = ruled ? settings.rule(0.04 * em, em: em) : 0
        let width = body.width + 2 * sep, top = body.height + sep + rule, bottom = -(body.depth + sep + rule)
        var box = Box()
        if let background {
            var fill = Box(); fill.addRule(x: 0, y: bottom, width: width, height: top - bottom, node: node)
            box.add(painted(fill, background), x: 0, y: 0)
        }
        if ruled {
            var frame = Box()
            frame.addRule(x: 0, y: bottom, width: width, height: rule, node: node)
            frame.addRule(x: 0, y: top - rule, width: width, height: rule, node: node)
            frame.addRule(x: 0, y: bottom + rule, width: rule, height: top - bottom - 2 * rule, node: node)
            frame.addRule(x: width - rule, y: bottom + rule, width: rule, height: top - bottom - 2 * rule, node: node)
            // An unpaintable border keeps the current color, as CSS ignores it.
            if let paint = border?.paint { frame = painted(frame, paint) }
            box.add(frame, x: 0, y: 0)
        }
        box.add(Self.atomic(body), x: sep, y: 0)
        box.width = width; box.height = top; box.depth = -bottom
        return Self.atomic(box)
    }

    /// One ordinary atom, as KaTeX's makeSpan(["mord"], …) wrapper.
    private static func atomic(_ body: Box) -> Box {
        var box = body
        box.atom = .ordinary; box.italic = 0; box.fragments = nil; box.isSymbol = false
        box.isClasslessMiddle = false; box.featureScriptAnchor = nil
        box.correctionFamily = nil; box.followingFamily = nil
        return box
    }

    /// The same measures with nothing drawn, fragments included.
    private static func invisible(_ body: Box) -> Box {
        var box = body
        box.primitives = []; box.ink = nil
        box.fragments = body.fragments?.map { fragment in
            var hidden = fragment
            hidden.primitives = []; hidden.ink = nil
            hidden.fragments = fragment.fragments.map { $0.map { var f = $0; f.primitives = []; f.ink = nil; f.fragments = nil; return f } }
            return hidden
        }
        return box
    }
}

extension Worker {
    /// KaTeX's color.js makes a fragment: every piece of it carries the paint,
    /// so the color survives when the enclosing list takes the fragments apart.
    func painted(_ body: Box, _ color: DisplayColor) -> Box {
        func wrap(_ box: Box) -> Box {
            var result = box
            if !box.primitives.isEmpty { result.primitives = [.beginPaint(color)] + box.primitives + [.endPaint] }
            result.fragments = box.fragments?.map(wrap)
            return result
        }
        return wrap(body)
    }
}
