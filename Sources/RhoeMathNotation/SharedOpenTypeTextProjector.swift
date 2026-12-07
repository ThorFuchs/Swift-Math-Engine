import RhoeMathModel

/// Bounded projection of a live shared-source result. It keeps the original
/// text spans and math meaning; no font fallback or caller-supplied map.
public struct SharedOpenTypeTextProjector: Sendable {
    public init() {}
    public func project(_ compilation: AuthenticatedMacroCompilation) throws -> SharedOpenTypeTextProjection {
        let doc = compilation.notation
        let selection = compilation.request.selection
        let structural = selection == .sharedV3 || selection == .sharedV4 || selection == .sharedV5 || selection == .sharedV6 || selection == .sharedV7 || selection == .sharedV8 || (selection == .sharedV9 || (selection == .sharedV10 || (selection == .sharedV11 || (selection == .sharedV12 || (selection == .sharedV13 || (selection == .sharedV14 || selection == .sharedV15))))))
        guard selection == .sharedV1 || structural,
              doc.schemaVersion == selection.notationSchemaVersion,
              doc.draft.registry == (try W24Contract.sourceRegistry),
              doc.draft.producer == .compatibilityCompiler(revision: selection.compilerProducer) else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "Shared text projection requires its exact live source")
        }
        let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        var styles: [NodeID: TextStyleIntent] = [:], pending: [(NodeID, TextStyleIntent?)] = [(doc.draft.root, nil)]
        while let (id, inherited) = pending.popLast() {
            guard let node = nodes[id] else { throw ContractError.invalid("Missing shared text owner") }
            var style = inherited
            if let scope = node.textIntent?.scopeContent {
                let effective = scope.effectiveStyle
                let selectedSharedStyle = selection == .sharedV15 && OpenTypeTextFace.sharedFace(for: effective) != nil
                guard selectedSharedStyle || (effective.inheritedMathFont == nil &&
                      ((selection == .sharedV6 || selection == .sharedV7 || selection == .sharedV8 || (selection == .sharedV9 || (selection == .sharedV10 || (selection == .sharedV11 || (selection == .sharedV12 || (selection == .sharedV13 || (selection == .sharedV14 || selection == .sharedV15))))))) ? (effective.family == nil || effective.family == .roman)
                       : (scope.command == .text && effective.family == nil && effective.weight == nil && effective.shape == nil))) else {
                    throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: id, message: "Only plain authored text is selected")
                }
                style = effective
            }
            if node.textIntent?.isMathTransition == true { style = nil }
            if node.textIntent?.leafContent != nil { guard let style else { throw ContractError.invalid("Unowned shared text leaf") }; styles[id] = style }
            guard node.kind.children.count <= doc.budgets.nodes - pending.count else { throw ContractError.limitExceeded("shared text projection") }
            for child in node.kind.children.reversed() { pending.append((child, style)) }
        }
        var remaining = min(doc.budgets.tokens, doc.budgets.drawOperations)
        var atoms: [TextOpenTypeStyledProjection.Atom] = []
        var delimiters: [OpenTypeSemanticDelimiter] = []
        for node in doc.draft.nodes {
            if selection == .sharedV15, let recipe = node.fontRecipe {
                guard W24Contract.admitsSelectedFontRecipe(recipe) else {
                    throw OpenTypeProjectionFailure(code: .resourceMismatch, nodeID: node.id, message: "Unselected font recipe")
                }
                if !StyledDigitContract.admits(recipe) {
                    try OpenTypeSemanticProjector().requireCommonEncodedFontStyle(recipe, node: node)
                }
            }
            if structural, let intent = node.delimiterIntent {
                guard remaining > 0, let definition = intent.definition,
                      definition.logicalText.unicodeScalars.count <= 1 else {
                    throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Shared delimiter is outside the selected map")
                }
                remaining -= 1
                delimiters.append(try .init(nodeID: node.id, logicalScalar: definition.logicalText.unicodeScalars.first?.value,
                    intent: intent, selection: OpenTypeMathContract.semanticMapIdentity(for: selection.openTypeProfile)))
                continue
            }
            switch node.kind {
            case .atom(_, _, let cls, let variant):
                let scalars: [UInt32]
                if let leaf = node.textIntent?.leafContent {
                    scalars = leaf.logicalText.unicodeScalars.map(\.value)
                    let composed = selection == .sharedV15 && SharedTextUnicodeV15.accentCommand(for: leaf.logicalText) != nil
                    let selectedSymbol = selection == .sharedV15 && scalars.count == 1 && (SharedTextUnicodeV15.symbolScalars.contains(scalars[0]) || SharedTextUnicodeV15.kaTeXRecipe(for: scalars[0]) != nil)
                    guard styles[node.id] != nil, (composed || selectedSymbol || (scalars.count == 1 &&
                          scalars.allSatisfy(((selection == .sharedV12 || (selection == .sharedV13 || (selection == .sharedV14 || selection == .sharedV15))) ? TextOpenTypeUnicodeResourcePolicy.textScalars.union(SharedTextUnicodeV12.scalars) : selection == .sharedV11 ? TextOpenTypeUnicodeResourcePolicy.textScalars.union(SharedTextUnicodeV11.scalars) : selection == .sharedV10 ? TextOpenTypeUnicodeResourcePolicy.textScalars.union(SharedTextUnicodeV10.scalars) : selection == .sharedV9 ? TextOpenTypeUnicodeResourcePolicy.textScalars.union(SharedTextUnicodeV9.scalars) : selection == .sharedV8 ? TextOpenTypeUnicodeResourcePolicy.textScalars.union(SharedTextUnicodeV8.scalars) : selection == .sharedV7 ? TextOpenTypeUnicodeResourcePolicy.textScalars.union(SharedTextUnicodeV7.scalars) : selection == .sharedV6 ? TextOpenTypeUnicodeResourcePolicy.textScalars : TextOpenTypeResourcePolicy.textScalars).contains))), remaining >= scalars.count else {
                        throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Shared text leaf outside selected resources")
                    }
                    remaining -= scalars.count
                } else {
                    scalars = try OpenTypeLogicalScalars.atom(node, remaining: &remaining)
                    guard scalars.allSatisfy(OpenTypeW26DotlessContract.logicalScalars.contains) else {
                        throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Shared math leaf outside the pinned logical map")
                    }
                }
                atoms.append(.init(nodeID: node.id, scalars: scalars, atomClass: cls, variant: variant, textStyle: styles[node.id]))
            case .row, .group:
                guard structural || (node.fenceIntent == nil && node.operatorIntent == nil && node.glueIntent == nil && node.spaceIntent == nil &&
                      (node.decorationIntent == nil || node.decorationIntent?.kind.recipe == .brace)) else {
                    throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Shared structural intent is outside the selected slice")
                }
            case .scripts, .fraction, .radical: break
            case .table where structural: break
            case .largeOperator where structural:
                guard let definition = node.operatorIntent?.definition else {
                    throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Missing shared operator definition")
                }
                let scalars: [UInt32]
                switch definition.kind {
                case .symbol: scalars = try OpenTypeLogicalScalars.largeOperator(node, remaining: &remaining)
                case .builtInName: scalars = try OpenTypeLogicalScalars.namedOperator(node, remaining: &remaining)
                default: throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Body operator is not selected")
                }
                guard scalars.allSatisfy(OpenTypeW26DotlessContract.logicalScalars.contains) else {
                    throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Shared operator is outside the pinned map")
                }
                atoms.append(.init(nodeID: node.id, scalars: scalars, atomClass: .operator, variant: .normal, textStyle: nil))
            default: throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: node.id, message: "Shared structure is outside the selected slice")
            }
        }
        return .init(compilation: compilation, atoms: atoms, delimiters: delimiters)
    }
}
