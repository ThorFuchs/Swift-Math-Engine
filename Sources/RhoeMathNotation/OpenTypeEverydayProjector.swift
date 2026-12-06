import RhoeMathModel

// Explicit layout selections retain the exact E-selected W24 source tuple.
// No private expanded map, alternate document or physical fallback is created.
extension OpenTypeSemanticProjector {
    func projectEveryday(_ document: ValidatedNotationDocument,
                         profile: LayoutProfile = .openTypeW24) throws -> OpenTypeSemanticProjection {
        if (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))), let text = document.draft.nodes.first(where: { $0.textIntent != nil }) {
            throw OpenTypeProjectionFailure(code: .unsupportedFeature, nodeID: text.id,
                message: "Shared OpenType text requires an explicit combined math/text owner")
        }
        let producer = try everydayProducer(for: profile)
        let macroSharedV11 = profile == .openTypeMacroSharedV11
        let macroSharedV15 = profile == .openTypeMacroSharedV15
        let macroSharedV14 = profile == .openTypeMacroSharedV14
        let macroSharedV13 = profile == .openTypeMacroSharedV13
        let macroSharedV12 = profile == .openTypeMacroSharedV12
        let macroSharedV10 = profile == .openTypeMacroSharedV10
        let macroSharedV9 = profile == .openTypeMacroSharedV9
        let macroSharedV8 = profile == .openTypeMacroSharedV8
        let macroSharedV7 = profile == .openTypeMacroSharedV7
        let macroSharedV6 = profile == .openTypeMacroSharedV6
        let macroSharedV5 = profile == .openTypeMacroSharedV5
        let macroSharedV4 = profile == .openTypeMacroSharedV4
        let macroSharedV3 = profile == .openTypeMacroSharedV3
        let macroSharedV2 = profile == .openTypeMacroSharedV2 || macroSharedV3 || macroSharedV4 || macroSharedV5 || macroSharedV6 || macroSharedV7 || macroSharedV8 || macroSharedV9 || macroSharedV10 || macroSharedV11 || macroSharedV12 || macroSharedV13 || macroSharedV14 || macroSharedV15
        let macroShared = profile == .openTypeMacroSharedV1 || macroSharedV2
        let macroBuiltins = profile == .openTypeMacroBuiltinsV1 || macroShared
        let macroDefinitionsV2 = profile == .openTypeMacroDefinitionsV2 || macroBuiltins
        let macroDefinitions = profile == .openTypeMacroDefinitionsV1 || macroDefinitionsV2
        let macroExtendedStructures = (profile == .openTypeMacroStructuresV2 || macroDefinitions)
        let macroStructures = profile == .openTypeMacroStructuresV1
        let macroScripts = profile == .openTypeMacroScriptsV1
        let macro = macroExtendedStructures || macroStructures || macroScripts || profile == .openTypeMacroSymbolsV1
        guard document.schemaVersion == (macroSharedV15 ? MacroCompilationContract.sharedV15NotationSchemaVersion : macroSharedV14 ? MacroCompilationContract.sharedV14NotationSchemaVersion : macroSharedV13 ? MacroCompilationContract.sharedV13NotationSchemaVersion : macroSharedV12 ? MacroCompilationContract.sharedV12NotationSchemaVersion : macroSharedV11 ? MacroCompilationContract.sharedV11NotationSchemaVersion : macroSharedV10 ? MacroCompilationContract.sharedV10NotationSchemaVersion : macroSharedV9 ? MacroCompilationContract.sharedV9NotationSchemaVersion : macroSharedV8 ? MacroCompilationContract.sharedV8NotationSchemaVersion : macroSharedV7 ? MacroCompilationContract.sharedV7NotationSchemaVersion : macroSharedV6 ? MacroCompilationContract.sharedV6NotationSchemaVersion : macroSharedV5 ? MacroCompilationContract.sharedV5NotationSchemaVersion : macroSharedV4 ? MacroCompilationContract.sharedV4NotationSchemaVersion : macroSharedV3 ? MacroCompilationContract.sharedV3NotationSchemaVersion : macroSharedV2 ? MacroCompilationContract.sharedV2NotationSchemaVersion : macroShared ? MacroCompilationContract.sharedNotationSchemaVersion : macroBuiltins ? MacroCompilationContract.builtinsNotationSchemaVersion : macroDefinitionsV2 ? MacroCompilationContract.definitionsV2NotationSchemaVersion : macroDefinitions ? MacroCompilationContract.definitionsNotationSchemaVersion : macroExtendedStructures ? MacroCompilationContract.structuresV2NotationSchemaVersion : macroStructures ? MacroCompilationContract.structuresNotationSchemaVersion : macroScripts ? MacroCompilationContract.scriptsNotationSchemaVersion : macro ? MacroCompilationContract.notationSchemaVersion : W24Contract.notationSchemaVersion),
              document.draft.atomContractRevision == FeatureContract.revision,
              document.draft.registry == (try W24Contract.sourceRegistry),
              document.draft.sources.primary.profile == W24Contract.sourceProfile,
              document.draft.producer == .compatibilityCompiler(revision: macroSharedV15 ? MacroCompilationContract.sharedV15CompilerProducer : macroSharedV14 ? MacroCompilationContract.sharedV14CompilerProducer : macroSharedV13 ? MacroCompilationContract.sharedV13CompilerProducer : macroSharedV12 ? MacroCompilationContract.sharedV12CompilerProducer : macroSharedV11 ? MacroCompilationContract.sharedV11CompilerProducer : macroSharedV10 ? MacroCompilationContract.sharedV10CompilerProducer : macroSharedV9 ? MacroCompilationContract.sharedV9CompilerProducer : macroSharedV8 ? MacroCompilationContract.sharedV8CompilerProducer : macroSharedV7 ? MacroCompilationContract.sharedV7CompilerProducer : macroSharedV6 ? MacroCompilationContract.sharedV6CompilerProducer : macroSharedV5 ? MacroCompilationContract.sharedV5CompilerProducer : macroSharedV4 ? MacroCompilationContract.sharedV4CompilerProducer : macroSharedV3 ? MacroCompilationContract.sharedV3CompilerProducer : macroSharedV2 ? MacroCompilationContract.sharedV2CompilerProducer : macroShared ? MacroCompilationContract.sharedCompilerProducer : macroBuiltins ? MacroCompilationContract.builtinsCompilerProducer : macroDefinitionsV2 ? MacroCompilationContract.definitionsV2CompilerProducer : macroDefinitions ? MacroCompilationContract.definitionsCompilerProducer : macroExtendedStructures ? MacroCompilationContract.structuresV2CompilerProducer : macroStructures ? MacroCompilationContract.structuresCompilerProducer : macroScripts ? MacroCompilationContract.scriptsCompilerProducer : macro ? MacroCompilationContract.compilerProducer : W24Contract.compilerProducer) else {
            throw OpenTypeProjectionFailure(code: .resourceMismatch,
                message: "Everyday projection requires the exact W24 source/compiler tuple")
        }
        // The V15 shared path accepts only the live authenticated macro result;
        // older finite profiles retain their original definition-source refusal.
        guard document.draft.sources.definitions.isEmpty || macroSharedV15 else {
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
                try requireCommonEncodedFontStyle(recipe, node: node)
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
        case .openTypeMacroSymbolsV1: "RC1.S2.B.opentype.macro.symbols.v1"
        case .openTypeMacroScriptsV1: "RC1.S2.B.opentype.macro.symbols-scripts.v1"
        case .openTypeMacroStructuresV1: "RC1.S2.B.opentype.macro.structures.v1"
        case .openTypeMacroStructuresV2: "RC1.S2.B.opentype.macro.structures.v2"
        case .openTypeMacroDefinitionsV1: "RC1.S2.B.opentype.macro.definitions.v1"
        case .openTypeMacroDefinitionsV2: "RC1.S2.B.opentype.macro.definitions.v2"
        case .openTypeMacroBuiltinsV1: "RC1.S2.B.opentype.macro.builtins.v1"
        case .openTypeMacroSharedV1: "RC1.S2.B.opentype.macro.shared.v1"
        case .openTypeMacroSharedV2: "RC1.S2.B.opentype.macro.shared.v2"
        case .openTypeMacroSharedV9: "RC1.S2.B.opentype.macro.shared.v9"
        case .openTypeMacroSharedV10: "RC1.S2.B.opentype.macro.shared.v10"
        case .openTypeMacroSharedV15: "RC1.S2.B.opentype.macro.shared.v15"; case .openTypeMacroSharedV14: "RC1.S2.B.opentype.macro.shared.v14"; case .openTypeMacroSharedV13: "RC1.S2.B.opentype.macro.shared.v13"; case .openTypeMacroSharedV12: "RC1.S2.B.opentype.macro.shared.v12"
        case .openTypeMacroSharedV11: "RC1.S2.B.opentype.macro.shared.v11"
        case .openTypeMacroSharedV8: "RC1.S2.B.opentype.macro.shared.v8"
        case .openTypeMacroSharedV7: "RC1.S2.B.opentype.macro.shared.v7"
        case .openTypeMacroSharedV6: "RC1.S2.B.opentype.macro.shared.v6"
        case .openTypeMacroSharedV5: "RC1.S2.B.opentype.macro.shared.v5"
        case .openTypeMacroSharedV4: "RC1.S2.B.opentype.macro.shared.v4"
        case .openTypeMacroSharedV3: "RC1.S2.B.opentype.macro.shared.v3"
        case .openTypeW25: OpenTypeW25Contract.projectionProducer
        case .openTypeW25V2: OpenTypeW26Contract.projectionProducer
        case .openTypeW25V3: OpenTypeW26AccentContract.projectionProducer
        case .openTypeW25V4: OpenTypeW26DecorationContract.projectionProducer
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
}
