import SwiftMathModel
import SwiftMathNotation

/// Candidate-output inspection predicate, not layout or a blanket blank waiver.
/// The painter and independent metric/artifact checks remain separate.
package enum OpenTypeEmptyPaintEligibility {
    package static let revision = "W19.O3.semantic-empty-null-only.v1"
    package static func permits(_ projection: OpenTypeSemanticProjection) throws -> Bool {
        guard projection.profile == .openTypeO3 else { return false }
        _ = try OpenTypeSemanticProjector().validate(projection)
        guard projection.atoms.isEmpty, !projection.delimiters.isEmpty,
              projection.delimiters.allSatisfy({ $0.logicalScalar == nil }) else { return false }
        let nodes = Dictionary(uniqueKeysWithValues: projection.document.draft.nodes.map { ($0.id, $0) })
        var stack = [(projection.document.draft.root, false)]
        var visits = 0
        while let (id, insideFraction) = stack.popLast() {
            guard let node = nodes[id], visits < projection.document.budgets.nodes else {
                throw ContractError.limitExceeded("Empty-paint structural inspection")
            }
            visits += 1
            var fraction = insideFraction
            switch node.kind {
            case .row, .group: break
            case .fraction: fraction = true
            case .atom:
                // Every admitted automatic null contributes positive texNullSpace.
                // Under a ruled fraction it requires paint, even with no glyph.
                guard !insideFraction, node.delimiterIntent != nil else { return false }
            default: return false
            }
            for child in node.kind.children { stack.append((child, fraction)) }
        }
        return visits == nodes.count
    }
}
