import RhoeMathModel

/// Placement only: mathematical cell layout and tag shaping are already complete.
/// Coordinates are drawing points and width excludes the renderer's padding.
struct EquationWidthPlacement {
    struct Extent { let width, minX, maxX: Double }
    let bodyX: Double
    let labelsX: [Double]

    static func isRoot(_ id: NodeID, root: NodeID, nodes: [NodeID: NotationNode]) -> Bool {
        var current = root, seen = Set<NodeID>()
        while seen.insert(current).inserted, let node = nodes[current] {
            if current == id { return true }
            switch node.kind {
            case .row(let children) where children.count == 1: current = children[0]
            case .group(let child): current = child
            default: return false
            }
        }
        return false
    }

    static func plan(width: Double, body: Extent, labels: [Extent], left: Bool, gap: Double) throws -> Self {
        let values = [width, body.width, body.minX, body.maxX, gap] + labels.flatMap { [$0.width, $0.minX, $0.maxX] }
        guard values.allSatisfy(\.isFinite), width > 0, body.width >= 0, gap >= 0,
              labels.allSatisfy({ $0.width >= 0 && $0.minX <= $0.maxX }) else {
            throw ContractError.invalid("Invalid equation placement geometry")
        }
        let bodyX = (width - body.width) / 2
        let bodyLeft = bodyX + min(0, body.minX)
        let bodyRight = bodyX + max(body.width, body.maxX)
        guard bodyLeft >= 0, bodyRight <= width else {
            throw Unsupported(message: "Equation exceeds the available width", spans: [])
        }
        var positions: [Double] = []
        for label in labels {
            let inkLeft = min(0, label.minX), inkRight = max(label.width, label.maxX)
            let x = left ? -inkLeft : width - inkRight
            let start = x + inkLeft, end = x + inkRight
            guard start >= 0, end <= width,
                  left ? end + gap <= bodyLeft : bodyRight + gap <= start else {
                throw Unsupported(message: "Equation tag would overlap the equation at the available width", spans: [])
            }
            positions.append(x)
        }
        return .init(bodyX: bodyX, labelsX: positions)
    }
}
