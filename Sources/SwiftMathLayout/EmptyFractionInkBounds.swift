import SwiftMathModel

/// New-F publication only: conservative origin/extent encoding of original Ink
/// endpoints and final owned rules. Logical metrics and paint are never changed.
enum EmptyFractionInkBounds {
    static func rect(for box: Box, root: NotationNode,
                     nodes: [NodeID: NotationNode]) throws -> MathRect {
        var envelope = box.ink
        if let ink = envelope {
            guard [ink.minX, ink.minY, ink.maxX, ink.maxY].allSatisfy(\.isFinite),
                  ink.minX <= ink.maxX, ink.minY <= ink.maxY else {
                throw failure(.invalidNotation, "invalid finite root ink endpoints", node: root)
            }
        }
        // A translated primitive's final origin + extent need not round like
        // a translated cached max endpoint. Enclose the final paint values too.
        for primitive in box.primitives {
            guard case .rule(let x, let y, let width, let height, let id) = primitive else { continue }
            guard let owner = nodes[id] else {
                throw failure(.invalidNotation, "unknown final rule owner \(id.rawValue)", node: root)
            }
            guard [x, y, width, height].allSatisfy(\.isFinite), width > 0, height > 0 else {
                throw failure(.invalidNotation, "invalid finite positive final rule", node: owner)
            }
            guard (x + width).isFinite, (y + height).isFinite,
                  x + width > x, y + height > y else {
                throw failure(.resourceExhausted, "unrepresentable positive final rule endpoint", node: owner)
            }
            let bounds = try Ink(minX: x, minY: y,
                maxX: upperSum(x, width, node: owner), maxY: upperSum(y, height, node: owner))
            envelope = envelope.map { $0.union(bounds) } ?? bounds
        }
        let ink = envelope ?? Ink(minX: 0, minY: 0, maxX: 0, maxY: 0)
        let width = try upperSum(ink.maxX, -ink.minX, node: root)
        let height = try upperSum(ink.maxY, -ink.minY, node: root)
        guard width >= 0, height >= 0,
              (ink.minX + width).isFinite, (ink.minY + height).isFinite,
              ink.minX + width >= ink.maxX, ink.minY + height >= ink.maxY else {
            throw failure(.resourceExhausted, "unrepresentable conservative public ink extent", node: root)
        }
        return try MathRect(origin: .init(x: DrawingPoints(ink.minX), y: DrawingPoints(ink.minY)),
                            width: DrawingPoints(width), height: DrawingPoints(height))
    }

    /// Error-free TwoSum, followed by directed upper rounding. With finite
    /// intermediates, sum + residual is the exact real sum of the two operands.
    /// This also handles subtraction by passing the negated lower endpoint.
    private static func upperSum(_ a: Double, _ b: Double, node: NotationNode) throws -> Double {
        let sum = a + b
        let virtualB = sum - a
        let virtualA = sum - virtualB
        let residualA = a - virtualA, residualB = b - virtualB
        let residual = residualA + residualB
        guard [a, b, sum, virtualB, virtualA, residualA, residualB, residual].allSatisfy(\.isFinite) else {
            throw failure(.resourceExhausted, "nonfinite conservative endpoint arithmetic", node: node)
        }
        let upper = residual > 0 ? sum.nextUp : sum
        guard upper.isFinite else {
            throw failure(.resourceExhausted, "no finite upper endpoint representation", node: node)
        }
        return upper
    }

    private static func failure(_ code: Diagnostic.Code, _ message: String,
                                node: NotationNode) -> EmptyFractionGeometry.Failure {
        .init(code: code, message: "F0 ink bounds node \(node.id.rawValue): " + message, spans: node.origin.spans)
    }
}
