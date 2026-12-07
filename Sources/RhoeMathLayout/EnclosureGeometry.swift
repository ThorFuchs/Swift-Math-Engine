import Foundation
import RhoeMathModel

/// Shared vector geometry for KaTeX's enclosure strokes. Cancellation keeps
/// the body's logical extents while its ink can extend outside them.
enum EnclosureGeometry {
    struct Point { let x, y: Double }
    struct Mark { let vertices: [Point]; let ink: Ink }

    /// Pinned getBaseElem unwraps singleton ordinary groups, colors and fonts,
    /// but not nested decorations, explicit style changes or text boxes.
    static func isCharacter(_ root: NodeID, nodes: [NodeID: NotationNode]) -> Bool {
        var current = root
        for _ in 0..<nodes.count {
            guard let node = nodes[current], node.decorationIntent == nil, node.generalizedFractionIntent == nil,
                  node.spaceIntent == nil, node.operatorIntent == nil, node.fenceIntent == nil,
                  node.delimiterIntent == nil, node.operatorNameAtom == nil, node.mathStyle == nil,
                  node.atomClassOverride == nil, node.glueIntent == nil, node.textIntent == nil,
                  node.presentationIntent?.preservesInheritedPaint != true else { return false }
            switch node.kind {
            case .atom: return true
            case .group(let child): current = child
            case .row(let children) where children.count == 1: current = children[0]
            default: return false
            }
        }
        return false
    }

    static func marks(_ kind: EnclosureKind, width: Double, height: Double, depth: Double,
                      em: Double, xHeight: Double, character: Bool) throws -> [Mark] {
        guard [width, height, depth, em, xHeight].allSatisfy(\.isFinite), width >= 0,
              height >= 0, depth >= 0, em > 0, xHeight > 0 else {
            throw ContractError.limitExceeded("Invalid enclosure geometry")
        }
        if kind == .sout {
            guard width > 0 else { return [] }
            let bottom = 0.5 * xHeight, top = bottom + 0.08 * em
            return [try mark([.init(x: 0, y: bottom), .init(x: width, y: bottom),
                              .init(x: width, y: top), .init(x: 0, y: top)])]
        }
        let x0 = character ? 0 : -0.2 * em, x1 = character ? width : width + 0.2 * em
        let y0 = -depth - (character ? 0.2 * em : 0), y1 = height + (character ? 0.2 * em : 0)
        guard x1 > x0, y1 > y0 else { return [] }
        func line(up: Bool) throws -> Mark? {
            let a = Point(x: x0, y: up ? y0 : y1), b = Point(x: x1, y: up ? y1 : y0)
            let dx = b.x - a.x, dy = b.y - a.y, length = hypot(dx, dy), half = 0.023 * em
            guard length.isFinite, length > 0, half.isFinite, half > 0 else { throw ContractError.limitExceeded("Invalid cancellation stroke") }
            let nx = -dy / length * half, ny = dx / length * half
            var polygon = [Point(x: a.x + nx, y: a.y + ny), Point(x: b.x + nx, y: b.y + ny),
                           Point(x: b.x - nx, y: b.y - ny), Point(x: a.x - nx, y: a.y - ny)]
            // SVG clips its line to the source viewport. Clip the common
            // vector outline once, before any renderer sees it.
            for edge in 0..<4 {
                func inside(_ p: Point) -> Bool {
                    switch edge { case 0: p.x >= x0; case 1: p.x <= x1; case 2: p.y >= y0; default: p.y <= y1 }
                }
                func intersection(_ a: Point, _ b: Point) -> Point {
                    if edge < 2 {
                        let x = edge == 0 ? x0 : x1, t = (x - a.x) / (b.x - a.x)
                        return .init(x: x, y: a.y + t * (b.y - a.y))
                    }
                    let y = edge == 2 ? y0 : y1, t = (y - a.y) / (b.y - a.y)
                    return .init(x: a.x + t * (b.x - a.x), y: y)
                }
                guard let last = polygon.last else { return nil }
                var output: [Point] = [], previous = last
                for current in polygon {
                    let a = inside(previous), b = inside(current)
                    if a != b { output.append(intersection(previous, current)) }
                    if b { output.append(current) }
                    previous = current
                }
                polygon = output
            }
            return polygon.count >= 3 ? try mark(polygon) : nil
        }
        var result: [Mark] = []
        if kind == .cancel || kind == .xcancel, let item = try line(up: true) { result.append(item) }
        if kind == .bcancel || kind == .xcancel, let item = try line(up: false) { result.append(item) }
        return result
    }

    /// Pinned steinmetz phase path: a fixed-width diagonal and a clipped
    /// horizontal rule. The body is shifted by the reference's reserved pad.
    static func phase(width: Double, height: Double, depth: Double, em: Double, nominal: Double, xHeight: Double) throws -> (offset: Double, mark: Mark) {
        guard [width, height, depth, em, nominal, xHeight].allSatisfy(\.isFinite), width >= 0,
              height >= 0, depth >= 0, em > 0, nominal > 0, xHeight > 0 else {
            throw ContractError.limitExceeded("Invalid phase geometry")
        }
        let weight = 0.06 * nominal, clearance = 0.35 * xHeight
        let angleHeight = height + depth + weight + clearance
        let offset = angleHeight / 2 + weight, right = offset + width
        let bottom = -depth - weight - clearance
        let top = bottom + angleHeight
        let points: [Point] = [.init(x: right, y: bottom), .init(x: 0, y: bottom),
            .init(x: angleHeight / 2, y: top), .init(x: angleHeight / 2 + 0.065 * em, y: top - 0.045 * em),
            .init(x: 0.145 * em, y: bottom + 0.08 * em), .init(x: right, y: bottom + 0.08 * em)]
        // KaTeX clips the 400em path to the decorated body's actual width.
        var clipped: [Point] = [], previous = points[points.count - 1]
        for current in points {
            let a = previous.x <= right, b = current.x <= right
            if a != b {
                let t = (right - previous.x) / (current.x - previous.x)
                clipped.append(.init(x: right, y: previous.y + t * (current.y - previous.y)))
            }
            if b { clipped.append(current) }
            previous = current
        }
        return (offset, try mark(clipped))
    }

    /// The reference's actuarial-angle hbox has one-mu side padding,
    /// a three-rule clearance above, and a minimum quarter-em depth.
    static func angl(width: Double, height: Double, depth: Double, em: Double, rule: Double) throws -> (offset: Double, width: Double, top: Double, bottom: Double, marks: [Mark]) {
        guard [width, height, depth, em, rule].allSatisfy(\.isFinite), width >= 0,
              height >= 0, depth >= 0, em > 0, rule > 0 else { throw ContractError.limitExceeded("Invalid actuarial angle geometry") }
        let pad = 0.03889 * em, totalWidth = width + 2 * pad
        let top = height + 4 * rule, bottom = -max(depth, 0.25 * em)
        // One closed contour avoids applying translucent foreground twice at
        // the corner where the two rules meet.
        let inner = max(0, totalWidth-rule)
        let outline = try mark([.init(x: 0, y: top-rule), .init(x: inner, y: top-rule),
                                .init(x: inner, y: bottom), .init(x: totalWidth, y: bottom),
                                .init(x: totalWidth, y: top), .init(x: 0, y: top)])
        return (pad, totalWidth, top, bottom, [outline])
    }

    private static func mark(_ points: [Point]) throws -> Mark {
        guard !points.isEmpty, points.count <= 12, points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }),
              let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
              let minY = points.map(\.y).min(), let maxY = points.map(\.y).max() else {
            throw ContractError.limitExceeded("Invalid enclosure outline")
        }
        return .init(vertices: points, ink: .init(minX: minX, minY: minY, maxX: maxX, maxY: maxY))
    }
    /// Strikeout's reference vlist may increase height for a very short body;
    /// the drawn CSS border can extend farther than that logical strut.
    static func logicalHeight(_ kind: EnclosureKind, bodyHeight: Double, xHeight: Double, nominal: Double, rule: Double) throws -> Double {
        guard [bodyHeight, xHeight, nominal, rule].allSatisfy(\.isFinite), bodyHeight >= 0,
              xHeight > 0, nominal > 0, rule > 0 else { throw ContractError.limitExceeded("Invalid enclosure strut") }
        return kind == .sout ? max(bodyHeight, 0.5 * xHeight + rule * nominal) : bodyHeight
    }
    static func points(_ mark: Mark) throws -> [MathPoint] {
        try mark.vertices.map { .init(x: try DrawingPoints($0.x), y: try DrawingPoints($0.y)) }
    }
}
