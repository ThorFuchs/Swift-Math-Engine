import SwiftMathModel

/// Source-bound, finite text projection. It retains the compiler-issued tree;
/// it neither parses source again nor chooses a glyph or physical font.
package struct TextOpenTypeProjector: Sendable {
    package init() {}

    package func project(_ compilation: AuthenticatedTextCompilation) throws -> TextOpenTypeProjection {
        guard compilation.request.selection != .inlineTextV3 && compilation.request.selection != .inlineTextV4 else {
            throw OpenTypeProjectionFailure(code: .unsupportedFeature, message: "Text accents require their own OpenType projection")
        }
        let document = compilation.notation
        var remaining = min(document.budgets.tokens, document.budgets.drawOperations)
        var atoms: [TextOpenTypeProjection.Atom] = []
        for node in document.draft.nodes {
            if case .scope(let command, _, _, _) = node.textIntent, command != .text {
                throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id,
                    message: "OpenType text styles require an explicit prepared face policy")
            }
            switch node.kind {
            case .atom(_, _, let cls, let variant):
                let scalars: [UInt32]
                if case .leaf(_, _, let logical) = node.textIntent {
                    scalars = logical.unicodeScalars.map(\.value)
                    let selected = compilation.request.selection == .inlineTextV2
                        ? TextOpenTypeUnicodeResourcePolicy.textScalars : TextOpenTypeResourcePolicy.textScalars
                    guard scalars.count == 1, scalars.allSatisfy(selected.contains) else {
                        throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id,
                            message: "Text leaf is outside the finite OpenType text scalar policy")
                    }
                    guard remaining >= scalars.count else {
                        throw OpenTypeProjectionFailure(code: .resourceExhausted, nodeID: node.id,
                            message: "OpenType text scalar budget exhausted")
                    }
                    remaining -= scalars.count
                } else {
                    scalars = try OpenTypeLogicalScalars.atom(node, remaining: &remaining)
                    guard scalars.allSatisfy(OpenTypeW24Contract.logicalScalars.contains) else {
                        throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id,
                            message: "Math leaf is outside the frozen W24 logical envelope")
                    }
                }
                atoms.append(.init(nodeID: node.id, scalars: scalars, atomClass: cls, variant: variant))
            case .row, .group:
                guard node.fenceIntent == nil, node.operatorIntent == nil, node.glueIntent == nil,
                      node.spaceIntent == nil, node.decorationIntent == nil else {
                    throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id,
                        message: "Structural intent is outside the initial OpenType text projection")
                }
            default:
                throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id,
                    message: "Structure is outside the initial OpenType text projection")
            }
        }
        return .init(compilation: compilation, atoms: atoms)
    }
}
