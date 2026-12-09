import SwiftMathModel

// Additive common-source lowering. Old O1/O2/O3 code and wire remain closed.
// This visits the already validated flat node array; it neither reparses source
// nor rebuilds structure, fonts, fences, script placement or math style.
extension OpenTypeSemanticProjector {
    func projectCommon(_ document: ValidatedNotationDocument) throws -> OpenTypeSemanticProjection {
        let map = try OpenTypeW23Contract.logicalMapIdentity
        guard document.schemaVersion == FeatureContract.schemaVersion,
              document.draft.atomContractRevision == FeatureContract.revision,
              document.draft.registry == (try W23Contract.sourceRegistry),
              document.draft.sources.primary.profile == W23Contract.sourceProfile,
              document.draft.producer == .compatibilityCompiler(revision: W23Contract.compilerProducer),
              map == (try OpenTypeMathContract.semanticMapIdentity(for: .openTypeW23)),
              W23Contract.openTypeProjectionProducer == (try OpenTypeMathContract.projectionProducer(for: .openTypeW23)) else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "Common projection requires the exact W23 source, compiler and logical map")
        }
        guard document.draft.sources.definitions.isEmpty else {
            throw OpenTypeProjectionFailure(code: .unsupportedFeature, message: "Common projection has no admitted author-definition expansion contract")
        }
        var atoms: [OpenTypeSemanticAtom] = []
        var delimiters: [OpenTypeSemanticDelimiter] = []
        var remaining = min(document.budgets.tokens, document.budgets.drawOperations)
        for node in document.draft.nodes {
            if let recipe = node.fontRecipe {
                guard W23Contract.admitsSelectedFontRecipe(recipe) else {
                    throw OpenTypeProjectionFailure(code: .resourceMismatch, nodeID: node.id,
                        message: "Font recipe is outside the exact W23 source selection")
                }
                try requireCommonEncodedFontStyle(recipe, node: node)
            }
            guard node.operatorNameAtom == nil else {
                throw commonUnsupported(node, "Named-operator text requires its separate selected semantic contract")
            }
            if let intent = node.delimiterIntent {
                guard case .atom(let text, .symbol, let cls, .normal) = node.kind,
                      cls == intent.atomClass, let definition = intent.definition,
                      OpenTypeW23Contract.delimiterIDs.contains(definition.id),
                      text.utf8.elementsEqual((definition.logicalText.isEmpty ? "." : definition.logicalText).utf8) else {
                    throw commonUnsupported(node, "Common delimiter lost its original logical definition/class")
                }
                let logical = definition.logicalText.unicodeScalars
                guard logical.count <= 1 else {
                    throw commonUnsupported(node, "Delimiter requires a finite scalar or original null endpoint")
                }
                if let value = logical.first?.value { try requireCommonScalars([value], node: node) }
                // A real null delimiter consumes one unit but contributes no
                // dot glyph. Retain fixed/middle/automatic and sizing ownership.
                guard remaining > 0 else {
                    throw OpenTypeProjectionFailure(code: .resourceExhausted, nodeID: node.id,
                        message: "Common semantic scalar/endpoint payload budget exceeded")
                }
                remaining -= 1
                delimiters.append(try .init(nodeID: node.id, logicalScalar: logical.first?.value,
                                            intent: intent, selection: map))
                continue
            }
            switch node.kind {
            case .atom(_, _, let cls, let variant):
                let values = try OpenTypeLogicalScalars.atom(node, remaining: &remaining)
                try requireCommonScalars(values, node: node)
                atoms.append(try .init(nodeID: node.id, scalars: values, atomClass: cls,
                                       variant: variant, selection: map))
            case .largeOperator(let id, _, _):
                guard let definition = node.operatorIntent?.definition, definition.id == id,
                      definition.kind == .symbol else {
                    throw commonUnsupported(node, "Common symbolic operator requires its original selected definition")
                }
                let values = try OpenTypeLogicalScalars.largeOperator(node, remaining: &remaining)
                try requireCommonScalars(values, node: node)
                atoms.append(try .init(nodeID: node.id, scalars: values, atomClass: .operator,
                                       variant: .normal, selection: map))
            case .row, .group, .fraction, .radical, .scripts, .table:
                // All child IDs, limits, overrides, styles, rules, spacing and
                // decoration metadata stay on the original validated document.
                // Geometry support is a separate per-request native stage.
                break
            }
        }
        return try .init(document: document, semanticMap: map, producer: W23Contract.openTypeProjectionProducer,
                         atoms: atoms, profile: .openTypeW23, delimiters: delimiters)
    }

    @discardableResult
    func validateCommon(_ projection: OpenTypeSemanticProjection) throws -> OpenTypeSemanticProjection {
        guard projection.semanticMap == (try OpenTypeW23Contract.logicalMapIdentity),
              projection.producer == W23Contract.openTypeProjectionProducer else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "Common semantic map/producer mismatch")
        }
        // Recompute every tuple. An allowed Unicode scalar, claimed producer or
        // valid DTO is not proof that it means the retained source node.
        let expected = try projectCommon(projection.document)
        guard projection.atoms == expected.atoms, projection.delimiters == expected.delimiters else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch,
                message: "Common scalar, class, variant, endpoint or original record order differs from retained notation")
        }
        return projection
    }

    /// The logical scalar must carry resolved alphabet intent in the one STIX
    /// face. Retaining a bold nonalphabetic recipe on the tree does not make a
    /// plain '+' glyph bold. No synthetic weight/slant or font fallback exists.
    /// Default/regular resolutions may deliberately ignore an alphabet request;
    /// those stay governed by their exact selected recipe, not the wrapper name.
    func requireCommonEncodedFontStyle(_ recipe: FontAtomRecipe, node: NotationNode) throws {
        switch recipe.physicalFace {
        case .mainRegular, .mathItalic, .amsRegular, .size1, .size2, .size3, .size4:
            return
        default: break
        }
        // Unicode mathematical alphanumerics and their finite BMP letter
        // companions encode the resolved family/style. A selected styled face
        // with any other logical scalar requires a separate reviewed STIX
        // representation, e.g. boldsymbol{+}, mathit{0}, mathfrak{0}.
        guard recipe.logicalText.unicodeScalars.allSatisfy({
            (0x1D400...0x1D7FF).contains($0.value) || Self.commonBMPAlphabetLetters.contains($0.value)
        }) else {
            throw commonUnsupported(node, "Resolved font style has no selected single-STIX logical scalar representation: " + recipe.id)
        }
    }

    private static let commonBMPAlphabetLetters: Set<UInt32> = [0x2102, 0x210A, 0x210B, 0x210C, 0x210D, 0x210E,
        0x2110, 0x2111, 0x2112, 0x2113, 0x2115, 0x2119, 0x211A, 0x211B, 0x211C, 0x211D,
        0x2124, 0x2128, 0x212C, 0x212D, 0x212F, 0x2130, 0x2131, 0x2133, 0x2134]

    private func requireCommonScalars(_ values: [UInt32], node: NotationNode) throws {
        guard values.allSatisfy({ OpenTypeW23Contract.logicalScalars.contains($0) }) else {
            throw commonUnsupported(node, "Original logical meaning is absent from the selected W23 scalar envelope")
        }
    }
    private func commonUnsupported(_ node: NotationNode, _ message: String) -> OpenTypeProjectionFailure {
        .init(code: .unsupportedFeature, nodeID: node.id, message: message)
    }
}
