import SwiftMathModel

/// Bounded projection of a live shared-source result. It keeps the original
/// text spans and math meaning; no font fallback or caller-supplied map.
package struct SharedOpenTypeTextProjector: Sendable {
    package init() {}
    /// The text scalars the one grammar admits (ParseTextFrame).
    private static let textScalars = TextOpenTypeUnicodeResourcePolicy.textScalars
        .union(SharedTextUnicodeV12.scalars).union([0x00e9, 0x00fc, 0x03b1]).union(KaTeXTextSymbols.scalars)
    /// The one grammar's notation with text, on the shared text profile.
    package func project(_ doc: ValidatedNotationDocument, profile: LayoutProfile) throws -> SharedOpenTypeTextProjection {
        guard doc.draft.registry == (try SourceContract.sourceRegistry) else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "Shared text projection requires its exact live source")
        }
        let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        var styles: [NodeID: TextStyleIntent] = [:], pending: [(NodeID, TextStyleIntent?)] = [(doc.draft.root, nil)]
        while let (id, inherited) = pending.popLast() {
            guard let node = nodes[id] else { throw ContractError.invalid("Missing shared text owner") }
            var style = inherited
            if let scope = node.textIntent?.scopeContent {
                let effective = scope.effectiveStyle
                guard effective.inheritedMathFont == nil else {
                    throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: id, message: "Only plain authored text is selected")
                }
                style = effective
            }
            if node.textIntent?.leafContent != nil { guard let style else { throw ContractError.invalid("Unowned shared text leaf") }; styles[id] = style }
            guard node.kind.children.count <= doc.budgets.nodes - pending.count else { throw ContractError.limitExceeded("shared text projection") }
            for child in node.kind.children.reversed() { pending.append((child, style)) }
        }
        var remaining = min(doc.budgets.tokens, doc.budgets.drawOperations)
        var atoms: [TextOpenTypeStyledProjection.Atom] = []
        var delimiters: [OpenTypeSemanticDelimiter] = []
        for node in doc.draft.nodes {
            if let intent = node.delimiterIntent {
                guard remaining > 0, let definition = intent.definition,
                      definition.logicalText.unicodeScalars.count <= 1 else {
                    throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Shared delimiter is outside the selected map")
                }
                remaining -= 1
                delimiters.append(try .init(nodeID: node.id, logicalScalar: definition.logicalText.unicodeScalars.first?.value,
                    intent: intent, selection: OpenTypeMathContract.semanticMapIdentity(for: profile)))
                continue
            }
            switch node.kind {
            case .atom(_, _, let cls, let variant):
                let scalars: [UInt32]
                // A styled Unicode letter in text is drawn as its math recipe.
                if let leaf = node.textIntent?.leafContent, node.fontRecipe == nil, node.compatibilityFace == nil {
                    scalars = leaf.logicalText.unicodeScalars.map(\.value)
                    guard styles[node.id] != nil, scalars.count == 1,
                          scalars.allSatisfy(Self.textScalars.contains), remaining >= scalars.count else {
                        throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "The math font has no text glyph for " + Self.quoted(leaf.logicalText))
                    }
                    remaining -= scalars.count
                } else {
                    scalars = try OpenTypeLogicalScalars.atom(node, remaining: &remaining)
                    guard scalars.allSatisfy(OpenTypeDotlessContract.logicalScalars.contains) else {
                        throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Shared math leaf outside the pinned logical map")
                    }
                }
                let mathFont = node.fontRecipe != nil || node.compatibilityFace != nil || (node.textIntent?.leafContent != nil
                    && scalars.allSatisfy(KaTeXTextSymbols.mathFontScalars.contains))
                atoms.append(.init(nodeID: node.id, scalars: scalars, atomClass: cls, variant: variant,
                                   textStyle: mathFont ? nil : styles[node.id]))
            case .row, .group: break
            case .scripts, .fraction, .radical: break
            case .table: break
            case .largeOperator:
                guard let definition = node.operatorIntent?.definition else {
                    throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Missing shared operator definition")
                }
                let scalars: [UInt32]
                switch definition.kind {
                case .symbol: scalars = try OpenTypeLogicalScalars.largeOperator(node, remaining: &remaining)
                case .builtInName: scalars = try OpenTypeLogicalScalars.namedOperator(node, remaining: &remaining)
                default: throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Body operator is not selected")
                }
                guard scalars.allSatisfy(OpenTypeDotlessContract.logicalScalars.contains) else {
                    throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Shared operator is outside the pinned map")
                }
                atoms.append(.init(nodeID: node.id, scalars: scalars, atomClass: .operator, variant: .normal, textStyle: nil))
            }
        }
        return .init(notation: doc, profile: profile, atoms: atoms, delimiters: delimiters)
    }
}

extension SharedOpenTypeTextProjector {
    /// Spells text for a diagnostic as `'試' (U+8A66)`, one entry per scalar.
    static func quoted(_ text: String) -> String {
        text.unicodeScalars.map { scalar in
            let hex = String(scalar.value, radix: 16, uppercase: true)
            let code = "U+" + String(repeating: "0", count: max(0, 4 - hex.count)) + hex
            return scalar.properties.isWhitespace ? code : "'\(scalar)' (" + code + ")"
        }.joined(separator: " ")
    }
}
