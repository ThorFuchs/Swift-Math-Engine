import SwiftMathModel

// Explicit layout selections retain the exact E-selected W24 source tuple.
// No private expanded map, alternate document or physical fallback is created.
extension OpenTypeSemanticProjector {
    func projectEveryday(_ document: ValidatedNotationDocument,
                         profile: LayoutProfile = .openTypeW24) throws -> OpenTypeSemanticProjection {
        if (profile == .openTypeMacroSharedV15), let text = document.draft.nodes.first(where: { $0.textIntent != nil }) {
            throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: text.id,
                message: "Shared OpenType text requires an explicit combined math/text owner")
        }
        let producer = try everydayProducer(for: profile)
        let macroSharedV15 = profile == .openTypeMacroSharedV15
        guard (document.schemaVersion == W24Contract.notationSchemaVersion && document.draft.producer == .compatibilityCompiler(revision: W24Contract.compilerProducer))
                  || (macroSharedV15 && document.schemaVersion == MacroCompilationContract.latestNotationSchemaVersion && document.draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.latestCompilerProducer)),
              document.draft.atomContractRevision == FeatureContract.revision,
              document.draft.registry == (try W24Contract.sourceRegistry),
              document.draft.sources.primary.profile == W24Contract.sourceProfile else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch,
                message: "Everyday projection requires the exact W24 source/compiler tuple")
        }
        guard document.draft.sources.definitions.isEmpty else {
            throw OpenTypeProjectionFailure(code: .unsupportedFeature,
                message: "Everyday projection does not admit author macro definitions")
        }
        let map: RegistryIdentity
        do {
            map = try OpenTypeMathContract.semanticMapIdentity(for: profile)
            guard try OpenTypeMathContract.projectionProducer(for: profile) == producer else {
                throw ContractError.invalid("Everyday projection producer differs from the selected contract")
            }
        } catch {
            throw OpenTypeProjectionFailure(code: .resourceMismatch,
                message: "Everyday semantic map/producer API is unavailable or mismatched")
        }
        let alphabets = try OpenTypeOperatorScopes.alphabets(document)
        var atoms: [OpenTypeSemanticAtom] = []
        var delimiters: [OpenTypeSemanticDelimiter] = []
        var remaining = min(document.budgets.tokens, document.budgets.drawOperations)
        for node in document.draft.nodes {
            if let recipe = node.fontRecipe {
                guard W24Contract.admitsSelectedFontRecipe(recipe) else {
                    throw OpenTypeProjectionFailure(code: .resourceMismatch, nodeID: node.id,
                        message: "Everyday font recipe differs from the exact selected source")
                }
                // The shared layout, tried last, draws such a scalar in the
                // regular face, as the earlier text route did.
                if profile != .openTypeMacroSharedV15 { try requireCommonEncodedFontStyle(recipe, node: node) }
            }
            if let intent = node.delimiterIntent {
                guard case .atom(let text, .symbol, let cls, .normal) = node.kind,
                      cls == intent.atomClass, let definition = intent.definition,
                      text.utf8.elementsEqual((definition.logicalText.isEmpty ? "." : definition.logicalText).utf8),
                      definition.logicalText.unicodeScalars.count <= 1 else {
                    throw everydayUnsupported(node, "Delimiter differs from its original logical definition")
                }
                guard remaining > 0 else {
                    throw OpenTypeProjectionFailure(code: .resourceExhausted, nodeID: node.id,
                        message: "Everyday semantic scalar/endpoint budget exhausted")
                }
                remaining -= 1
                do {
                    delimiters.append(try .init(nodeID: node.id,
                        logicalScalar: definition.logicalText.unicodeScalars.first?.value, intent: intent, selection: map))
                } catch {
                    throw everydayUnsupported(node, "Delimiter is outside E's selected everyday semantic envelope")
                }
                continue
            }
            switch node.kind {
            case .atom(_, _, let cls, let variant):
                let values: [UInt32]
                if node.operatorNameAtom != nil {
                    values = try OpenTypeLogicalScalars.operatorNameAtom(node, remaining: &remaining)
                } else {
                    values = try OpenTypeLogicalScalars.atom(node, remaining: &remaining)
                }
                atoms.append(try everydayAtom(node, values: values, cls: cls, variant: variant, map: map))
            case .largeOperator(let id, _, _):
                guard let definition = node.operatorIntent?.definition, definition.id.utf8.elementsEqual(id.utf8) else {
                    throw everydayUnsupported(node, "Operator lost its original selected definition")
                }
                let values: [UInt32]
                switch definition.kind {
                case .symbol: values = try OpenTypeLogicalScalars.largeOperator(node, remaining: &remaining)
                case .builtInName:
                    values = try OpenTypeLogicalScalars.namedOperator(node, alphabet: alphabets[node.id], remaining: &remaining)
                default: throw everydayUnsupported(node, "Body operator was replaced by a flat label")
                }
                atoms.append(try everydayAtom(node, values: values, cls: .operator, variant: .normal, map: map))
            case .row, .group, .fraction, .radical, .scripts, .table:
                // Original name body, limits, scripts, style, glue and typed
                // relation intent stay on this one validated document.
                break
            }
        }
        do {
            return try .init(document: document, semanticMap: map, producer: producer,
                atoms: atoms, profile: profile, delimiters: delimiters)
        } catch {
            throw OpenTypeProjectionFailure(code: .resourceMismatch,
                message: "Everyday projection DTO rejected its selected source/map/coverage tuple")
        }
    }

    @discardableResult
    func validateEveryday(_ projection: OpenTypeSemanticProjection) throws -> OpenTypeSemanticProjection {
        let producer = try everydayProducer(for: projection.profile)
        guard projection.semanticMap == (try OpenTypeMathContract.semanticMapIdentity(for: projection.profile)),
              projection.producer == producer else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch, message: "Foreign everyday projection identity")
        }
        let expected = try projectEveryday(projection.document, profile: projection.profile)
        guard projection.atoms == expected.atoms, projection.delimiters == expected.delimiters else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch,
                message: "Everyday projection changed logical scalars, classes, variants, endpoints or original record order")
        }
        return projection
    }

    private func everydayProducer(for profile: LayoutProfile) throws -> String {
        switch profile {
        case .openTypeW24: W24Contract.openTypeProjectionProducer
        case .openTypeMacroSharedV15: "RC1.S2.B.opentype.macro.shared.v15"
        case .openTypeW25V5, .openTypeRC1BraceLabelsV1: OpenTypeW26DotlessContract.projectionProducer
        default: throw OpenTypeProjectionFailure(code: .resourceMismatch,
            message: "Unadmitted everyday source projection profile")
        }
    }

    private func everydayAtom(_ node: NotationNode, values: [UInt32], cls: AtomClass,
                              variant: MathVariant, map: RegistryIdentity) throws -> OpenTypeSemanticAtom {
        do {
            // The actual E-owned constructor authenticates the exact selected
            // map/scalars. A cmap or a private union is never the authority.
            return try .init(nodeID: node.id, scalars: values, atomClass: cls, variant: variant, selection: map)
        } catch {
            throw everydayUnsupported(node, "Logical atom is outside E's selected everyday semantic envelope")
        }
    }
    private func everydayUnsupported(_ node: NotationNode, _ message: String) -> OpenTypeProjectionFailure {
        .init(code: .unsupportedFeature, nodeID: node.id, message: message)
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
    private func commonUnsupported(_ node: NotationNode, _ message: String) -> OpenTypeProjectionFailure {
        .init(code: .unsupportedFeature, nodeID: node.id, message: message)
    }
}
