import SwiftMathModel

/// Separately selected semantic candidate. It never loads fonts, substitutes
/// glyphs, shapes text, or changes the existing plain OpenType projection.
package struct TextOpenTypeStyledProjector: Sendable {
    package init() {}
    package func project(_ compilation: AuthenticatedTextCompilation) throws -> TextOpenTypeStyledProjection {
        try project(compilation, accentSelection: false, expanded: false, fractions: false)
    }
    /// New V3 source selection; the original V1 entry remains frozen.
    package func projectAccents(_ compilation: AuthenticatedTextCompilation) throws -> TextOpenTypeStyledProjection {
        try project(compilation, accentSelection: true, expanded: false, fractions: false)
    }
    /// Explicit expanded V3 route; older projections keep their boundaries.
    package func projectExpanded(_ compilation: AuthenticatedTextCompilation) throws -> TextOpenTypeStyledProjection {
        try project(compilation, accentSelection: true, expanded: true, fractions: false)
    }
    /// Additive V3 composition of ordinary ruled fractions and mixed text.
    /// Existing projection methods retain their previous structural limits.
    package func projectAccentsWithRuledFractions(_ compilation: AuthenticatedTextCompilation) throws -> TextOpenTypeStyledProjection {
        try project(compilation, accentSelection: true, expanded: false, fractions: true)
    }
    /// Additive V4 Unicode/scaled-text composition. The earlier V4 projection
    /// and the V3 ruled-fraction selection retain their original boundaries.
    package func projectExpandedWithRuledFractions(_ compilation: AuthenticatedTextCompilation) throws -> TextOpenTypeStyledProjection {
        guard compilation.request.selection == .inlineTextV4 else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "Expanded fraction composition requires V4 text")
        }
        return try project(compilation, accentSelection: true, expanded: true, fractions: true)
    }
    private func project(_ compilation: AuthenticatedTextCompilation, accentSelection: Bool, expanded: Bool, fractions: Bool) throws -> TextOpenTypeStyledProjection {
        guard compilation.request.selection == (accentSelection ? .inlineTextV3 : .inlineTextV1) || (expanded && compilation.request.selection == .inlineTextV4) else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "Styled candidate requires the exact v1 text source")
        }
        let document = compilation.notation
        let nodes = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
        var styles: [NodeID: TextStyleIntent] = [:]
        var pending: [(NodeID, TextStyleIntent?)] = [(document.draft.root, nil)]
        while let (id, inherited) = pending.popLast() {
            guard let node = nodes[id] else { throw ContractError.invalid("Missing styled projection node") }
            var style = inherited
            if case .scope(_, _, _, let effective) = node.textIntent { style = effective }
            if case .mathTransition = node.textIntent { style = nil }
            if case .leaf = node.textIntent, let style {
                // Roman is STIX Two Text; sans and monospace are IBM Plex Sans and Mono.
                guard style.inheritedMathFont == nil else {
                    throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: id,
                        message: "Styled OpenType text does not select an inherited math alphabet")
                }
                styles[id] = style
            }
            guard node.kind.children.count <= document.budgets.nodes - pending.count else {
                throw ContractError.limitExceeded("Styled OpenType projection traversal")
            }
            for child in node.kind.children.reversed() { pending.append((child, style)) }
        }
        var remaining = min(document.budgets.tokens, document.budgets.drawOperations)
        var atoms: [TextOpenTypeStyledProjection.Atom] = []
        for node in document.draft.nodes {
            switch node.kind {
            case .atom(_, _, let cls, let variant):
                let scalars: [UInt32]
                if case .leaf(_, _, let text) = node.textIntent {
                    scalars = text.unicodeScalars.map(\.value)
                    guard styles[node.id] != nil, scalars.count == 1,
                          scalars.allSatisfy({ TextOpenTypeResourcePolicy.textScalars.contains($0) || (expanded && ($0 == 0x00a3 || (compilation.request.selection == .inlineTextV4 && [0x00e9, 0x00fc, 0x03b1].contains($0)))) }) else {
                        throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Text leaf outside styled candidate envelope")
                    }
                    guard remaining >= scalars.count else {
                        throw OpenTypeProjectionFailure(code: .resourceExhausted, nodeID: node.id, message: "Styled text scalar budget exhausted")
                    }
                    remaining -= scalars.count
                } else {
                    scalars = try OpenTypeLogicalScalars.atom(node, remaining: &remaining)
                    guard scalars.allSatisfy(OpenTypeW24Contract.logicalScalars.contains) else {
                        throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Math leaf outside W24 envelope")
                    }
                }
                atoms.append(.init(nodeID: node.id, scalars: scalars, atomClass: cls, variant: variant, textStyle: styles[node.id]))
            case .row, .group:
                guard node.fenceIntent == nil, node.operatorIntent == nil, node.glueIntent == nil,
                      node.spaceIntent == nil, node.decorationIntent == nil else {
                    throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Unselected styled structural intent")
                }
            case .scripts where expanded: break
            case .fraction(_, _, .inherited, true) where fractions && node.generalizedFractionIntent == nil: break
            default:
                throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Unselected styled structure")
            }
        }
        let scope: TextOpenTypeStyledScope = fractions ? (expanded ? .expandedRuledFractionsAndEmptyV1 : .ruledFractionsAndEmptyV1) : .legacy
        return .init(compilation: compilation, atoms: atoms, scope: scope)
    }
}
