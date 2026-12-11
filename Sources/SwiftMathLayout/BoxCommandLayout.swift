import SwiftMathModel

extension Worker {
    /// KaTeX's phantom.js, smash.js and lap.js htmlBuilders over the laid-out body.
    func boxCommand(_ intent: BoxIntent, body: Box) -> Box {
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
        }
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
