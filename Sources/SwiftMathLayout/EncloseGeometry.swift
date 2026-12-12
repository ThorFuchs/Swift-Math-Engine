import SwiftMathModel

/// KaTeX's enclose.ts htmlBuilder geometry for the stroked notations, in the
/// caller's absolute units with y up. Both layouts place the body at bodyX
/// and draw the rules and filled polygons.
struct EncloseGeometry {
    struct Rect { let x, y, width, height: Double }
    struct Point { let x, y: Double }
    var bodyX = 0.0
    var width, height, depth: Double
    var rules: [Rect] = []
    var polygons: [[Point]] = []

    /// - Parameters:
    ///   - em: the current style's em.
    ///   - xHeight: the current style's x-height.
    ///   - rule: the default rule thickness at the current style.
    ///   - lineWeight: \phase's 0.6pt line weight.
    ///   - clearance: \phase's 0.35ex clearance.
    static func plan(_ notation: EncloseNotation, characterBox: Bool,
                     body w: Double, height h: Double, depth d: Double,
                     em: Double, xHeight: Double, rule: Double,
                     lineWeight: Double, clearance: Double) -> EncloseGeometry {
        var plan = EncloseGeometry(width: w, height: h, depth: d)
        switch notation {
        case .upDiagonalStrike, .downDiagonalStrike, .crossStrike:
            // A character box pads 0.2em above and below; any other body pads
            // 0.2em left and right (cancel-pad), taken back by cancel-lap's
            // negative margins. The strokes never change the box.
            let pad = 0.2 * em
            let area = characterBox ? Rect(x: 0, y: -(d + pad), width: w, height: h + d + 2 * pad)
                                    : Rect(x: -pad, y: -d, width: w + 2 * pad, height: h + d)
            guard area.width > 0, area.height > 0 else { return plan }
            let left = area.x, right = area.x + area.width, bottom = area.y, top = area.y + area.height
            let stroke = 0.046 * em
            if notation != .downDiagonalStrike {
                plan.polygons.append(band(from: .init(x: left, y: bottom), to: .init(x: right, y: top), width: stroke, clip: area))
            }
            if notation != .upDiagonalStrike {
                plan.polygons.append(band(from: .init(x: left, y: top), to: .init(x: right, y: bottom), width: stroke, clip: area))
            }
            plan.polygons.removeAll { $0.count < 3 }
        case .horizontalStrike:
            // katex-sout: a 0.08em rule at half the x-height.
            let thickness = 0.08 * em, middle = 0.5 * xHeight
            if w > 0 { plan.rules.append(.init(x: 0, y: middle - thickness / 2, width: w, height: thickness)) }
            plan.height = max(h, middle + thickness / 2)
            plan.depth = max(d, thickness / 2 - middle)
        case .actuarial:
            // anglpad: 1mu of script style either side; the rules run along the
            // top and the right, 3 rules above the body plus the rule itself.
            let pad = 0.03889 * em, topPad = 4 * rule, bottomPad = max(0, 0.25 * em - d)
            let width = w + 2 * pad, top = h + topPad, bottom = -(d + bottomPad)
            plan.bodyX = pad; plan.width = width; plan.height = top; plan.depth = -bottom
            plan.rules.append(.init(x: 0, y: top - rule, width: width, height: rule))
            plan.rules.append(.init(x: width - rule, y: bottom, width: rule, height: top - rule - bottom))
        case .phasorAngle:
            // phasePath in units of 1/1000 em, its long tail cut at the box's width.
            let angle = h + d + lineWeight + clearance, u = em / 1000
            let pad = angle / 2 + lineWeight
            let width = w + pad, top = h, bottom = -(d + lineWeight + clearance)
            plan.bodyX = pad; plan.width = width; plan.depth = -bottom
            let apex = angle / 2
            let points = [Point(x: width, y: bottom), Point(x: 0, y: bottom), Point(x: apex, y: top),
                          Point(x: apex + 65 * u, y: top - 45 * u), Point(x: 145 * u, y: bottom + 80 * u),
                          Point(x: width, y: bottom + 80 * u)]
            if width > 145 * u, angle > 80 * u { plan.polygons.append(points) }
        }
        return plan
    }

    /// A butt-capped stroke of the given width along a segment, clipped to the
    /// area as KaTeX's inline SVG clips it.
    private static func band(from a: Point, to b: Point, width: Double, clip: Rect) -> [Point] {
        let dx = b.x - a.x, dy = b.y - a.y, length = (dx * dx + dy * dy).squareRoot()
        guard length > 0 else { return [] }
        let nx = -dy / length * width / 2, ny = dx / length * width / 2
        let quad = [Point(x: a.x + nx, y: a.y + ny), Point(x: b.x + nx, y: b.y + ny),
                    Point(x: b.x - nx, y: b.y - ny), Point(x: a.x - nx, y: a.y - ny)]
        return clipped(quad, to: clip)
    }

    /// Sutherland–Hodgman against the four edges of an axis-aligned rectangle.
    private static func clipped(_ polygon: [Point], to r: Rect) -> [Point] {
        let edges: [(Point) -> Double] = [
            { $0.x - r.x }, { r.x + r.width - $0.x }, { $0.y - r.y }, { r.y + r.height - $0.y }
        ]
        var output = polygon
        for inside in edges {
            let input = output; output = []
            guard let last = input.last else { break }
            var previous = last
            for current in input {
                let pv = inside(previous), cv = inside(current)
                if (pv >= 0) != (cv >= 0) {
                    let t = pv / (pv - cv)
                    output.append(.init(x: previous.x + t * (current.x - previous.x), y: previous.y + t * (current.y - previous.y)))
                }
                if cv >= 0 { output.append(current) }
                previous = current
            }
        }
        return output
    }
}
