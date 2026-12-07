import Foundation

public enum AtomClass: String, Codable, Hashable, Sendable {
    case ordinary, binary, relation, open, close, punctuation, inner, `operator`
}
public enum MathVariant: String, Codable, Hashable, Sendable { case normal, italic, bold, boldItalic }
public enum AtomRole: String, Codable, Hashable, Sendable { case identifier, number, symbol, text }
public enum LimitsPolicy: String, Codable, Hashable, Sendable { case display, always, never }
public enum AttachmentPlacement: String, Codable, Hashable, Sendable { case side, operatorDefault, limits }
public enum FractionStyle: String, Codable, Hashable, Sendable { case inherited, display, text }

/// Closed first-slice vocabulary. Extension requires a new contract revision and backend dispositions.
public enum NotationKind: Codable, Hashable, Sendable {
    case atom(text: String, role: AtomRole, atomClass: AtomClass, variant: MathVariant)
    case row([NodeID])
    case group(NodeID)
    case fraction(numerator: NodeID, denominator: NodeID, style: FractionStyle, bar: Bool)
    case radical(radicand: NodeID, index: NodeID?)
    case scripts(base: NodeID, lower: NodeID?, upper: NodeID?, placement: AttachmentPlacement)
    case largeOperator(symbolID: String, text: String, limits: LimitsPolicy)
    case table(rows: [[NodeID]], intent: TableIntent)

    public var children: [NodeID] {
        switch self {
        case .atom, .largeOperator: []
        case .row(let children): children
        case .table(let rows, let intent): rows.flatMap { $0 } + intent.rowTags.map(\.label)
        case .group(let body): [body]
        case .fraction(let numerator, let denominator, _, _): [numerator, denominator]
        case .radical(let radicand, let index): [radicand] + (index.map { [$0] } ?? [])
        case .scripts(let base, let lower, let upper, _):
            [base] + (lower.map { [$0] } ?? []) + (upper.map { [$0] } ?? [])
        }
    }
}

public struct NotationNode: Codable, Hashable, Sendable {
    public let id: NodeID
    public let kind: NotationKind
    public let origin: NotationOrigin
    public let compatibilityFace: KaTeXAtomFace?
    public let coreText: String?
    public let fontScope: MathAlphabet?
    public let mathStyle: MathStyle?
    public let atomClassOverride: AtomClass?
    public let fontRecipe: FontAtomRecipe?
    public let operatorIntent: OperatorIntent?
    public let delimiterIntent: DelimiterIntent?
    public let fenceIntent: FenceIntent?
    public let operatorNameAtom: OperatorNameAtomIntent?
    public let glueIntent: MathGlueIntent?
    public let spaceIntent: ExplicitSpaceIntent?
    public let decorationIntent: DecorationIntent?
    public let generalizedFractionIntent: GeneralizedFractionIntent?
    public let rawDataAnnotation: RawDataAnnotation?
    public let negatedRelationIntent: NegatedRelationIntent?
    public let textIntent: TextNodeIntent?
    public let stackedAttachmentIntent: StackedAttachmentIntent?
    public let stretchArrowIntent: StretchArrowIntent?
    public let presentationIntent: PresentationIntent?
    public init(id: NodeID, kind: NotationKind, origin: NotationOrigin, compatibilityFace: KaTeXAtomFace? = nil, coreText: String? = nil,
                fontScope: MathAlphabet? = nil, mathStyle: MathStyle? = nil,
                atomClassOverride: AtomClass? = nil, fontRecipe: FontAtomRecipe? = nil,
                operatorIntent: OperatorIntent? = nil, delimiterIntent: DelimiterIntent? = nil,
                fenceIntent: FenceIntent? = nil, operatorNameAtom: OperatorNameAtomIntent? = nil,
                glueIntent: MathGlueIntent? = nil, spaceIntent: ExplicitSpaceIntent? = nil,
                decorationIntent: DecorationIntent? = nil, generalizedFractionIntent: GeneralizedFractionIntent? = nil,
                rawDataAnnotation: RawDataAnnotation? = nil, negatedRelationIntent: NegatedRelationIntent? = nil,
                textIntent: TextNodeIntent? = nil, stackedAttachmentIntent: StackedAttachmentIntent? = nil,
                stretchArrowIntent: StretchArrowIntent? = nil, presentationIntent: PresentationIntent? = nil) {
        self.id = id; self.kind = kind; self.origin = origin; self.compatibilityFace = compatibilityFace
        self.coreText = coreText
        self.fontScope = fontScope; self.mathStyle = mathStyle
        self.atomClassOverride = atomClassOverride; self.fontRecipe = fontRecipe
        self.operatorIntent = operatorIntent; self.delimiterIntent = delimiterIntent; self.fenceIntent = fenceIntent
        self.operatorNameAtom = operatorNameAtom; self.glueIntent = glueIntent; self.spaceIntent = spaceIntent
        self.decorationIntent = decorationIntent; self.generalizedFractionIntent = generalizedFractionIntent
        self.rawDataAnnotation = rawDataAnnotation; self.negatedRelationIntent = negatedRelationIntent
        self.textIntent = textIntent; self.stackedAttachmentIntent = stackedAttachmentIntent
        self.stretchArrowIntent = stretchArrowIntent; self.presentationIntent = presentationIntent
    }
}

public enum NotationProducer: Codable, Hashable, Sendable {
    case compatibilityCompiler(revision: String)
    case manualContractFixture(id: String)
}

/// Construction input; it cannot be passed to layout/export as validated notation.
public struct NotationDraft: Codable, Hashable, Sendable {
    public let sources: SourceArchive
    public let registry: RegistryIdentity
    public let mode: MathMode
    public let producer: NotationProducer
    public let root: NodeID
    public let nodes: [NotationNode]
    public let atomContractRevision: String?
    public init(sources: SourceArchive, registry: RegistryIdentity, mode: MathMode,
                producer: NotationProducer, root: NodeID, nodes: [NotationNode], atomContractRevision: String? = nil) {
        self.sources = sources; self.registry = registry; self.mode = mode
        self.producer = producer; self.root = root; self.nodes = nodes
        self.atomContractRevision = atomContractRevision
    }
}

/// Structural admission only. B owns syntax lowering and normalization, C owns geometry.
/// Schema 1 containment is a rooted tree: shared children and unreachable nodes are rejected.
public struct ValidatedNotationDocument: Codable, Hashable, Sendable {
    public let schemaVersion: Int
    public let draft: NotationDraft
    public let budgets: EngineBudgets

    public init(_ draft: NotationDraft, budgets: EngineBudgets = .init()) throws {
        try self.init(draft, budgets: budgets, authenticatedText: false)
    }

    package init(_ draft: NotationDraft, budgets: EngineBudgets, authenticatedText: Bool, authenticatedMacro: Bool = false) throws {
        let macroProducer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.compilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.scriptsCompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.structuresCompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.structuresV2CompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.definitionsCompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.definitionsV2CompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.builtinsCompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedCompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV2CompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV3CompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV4CompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV5CompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV6CompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV7CompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV8CompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV9CompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV10CompilerProducer)
            || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV11CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV12CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV13CompilerProducer) || (draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV14CompilerProducer) || draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV15CompilerProducer))
        guard authenticatedMacro || !macroProducer else {
            throw ContractError.invalid("Macro notation requires live authenticated compilation")
        }
        let sharedV11Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV11CompilerProducer)
        let sharedV12Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV12CompilerProducer)
        let sharedV13Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV13CompilerProducer)
        let sharedV15Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV15CompilerProducer)
        let sharedV14Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV14CompilerProducer)
        let sharedV10Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV10CompilerProducer)
        let sharedV9Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV9CompilerProducer)
        let sharedV8Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV8CompilerProducer)
        let sharedV7Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV7CompilerProducer)
        let sharedV6Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV6CompilerProducer)
        let sharedV5Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV5CompilerProducer)
        let sharedV4Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV4CompilerProducer)
        let sharedV3Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV3CompilerProducer)
        let sharedV2Producer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV2CompilerProducer)
        let sharedProducer = draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedCompilerProducer) || sharedV2Producer || sharedV3Producer || sharedV4Producer || sharedV5Producer || sharedV6Producer || sharedV7Producer || sharedV8Producer || sharedV9Producer || sharedV10Producer || sharedV11Producer || sharedV12Producer || sharedV13Producer || sharedV14Producer || sharedV15Producer
        guard !authenticatedMacro || (macroProducer && (!authenticatedText || sharedProducer)),
              !sharedProducer || (authenticatedMacro && authenticatedText) else {
            throw ContractError.invalid("Invalid macro authentication context")
        }
        guard draft.producer != .compatibilityCompiler(revision: MacroPilotContract.inspectionProducer) else {
            throw ContractError.invalid("Internal macro pilot drafts are not validated notation")
        }
        try draft.sources.validate(budgets: budgets)
        guard draft.atomContractRevision == nil || draft.atomContractRevision == SymbolAtomContract.revision
            || draft.atomContractRevision == FontStyleContract.revision || draft.atomContractRevision == OperatorDelimiterContract.revision
            || draft.atomContractRevision == TableContract.revision || draft.atomContractRevision == AuthoringContract.revision
            || draft.atomContractRevision == FeatureContract.revision else {
            throw ContractError.invalid("Unknown notation atom contract")
        }
        let features = draft.atomContractRevision == FeatureContract.revision
        let authoring = features || draft.atomContractRevision == AuthoringContract.revision
        let tables = authoring || draft.atomContractRevision == TableContract.revision
        let operators = tables || draft.atomContractRevision == OperatorDelimiterContract.revision
        let fonts = operators || draft.atomContractRevision == FontStyleContract.revision
        let symbols = fonts || draft.atomContractRevision == SymbolAtomContract.revision
        guard !draft.nodes.isEmpty, draft.nodes.count <= budgets.nodes else {
            throw ContractError.limitExceeded("nodes")
        }
        var nodes: [NodeID: NotationNode] = [:]
        for node in draft.nodes {
            // Existing decodable documents have no authority for text data.
            // A future explicit authenticated selection must validate it via a
            // separate path before any backend can consume it.
            guard authenticatedText || node.textIntent == nil else {
                throw ContractError.invalid("Text intent requires an authenticated text selection")
            }
            if let intent = node.presentationIntent {
                let isColorRow: Bool = { if case .row(let children) = node.kind { return children.count == 1 }; return false }()
                let isRightDelimiter: Bool = { if case .atom = node.kind { return node.delimiterIntent?.side == .right && intent.command == "\\color" }; return false }()
                guard authenticatedMacro && sharedV15Producer, (["\\color", "\\textcolor", "\\colorbox", "\\fcolorbox", "\\fbox"].contains(intent.command) || intent.enclosure != nil),
                      isColorRow || isRightDelimiter,
                      (intent.usesForegroundBorder || intent.enclosure != nil ? intent.argumentTokenIDs.isEmpty && intent.specification == "transparent" : !intent.argumentTokenIDs.isEmpty),
                      intent.argumentTokenIDs.count <= budgets.tokens,
                      intent.borderArgumentTokenIDs.count <= budgets.tokens,
                      [0, 2].contains(intent.bodyBraceTokenIDs.count),
                      ((intent.command == "\\fcolorbox" && intent.borderSpecification.flatMap(DisplayColor.parse) == intent.borderColor && intent.borderColor != nil && !intent.borderArgumentTokenIDs.isEmpty)
                       || (intent.command != "\\fcolorbox" && intent.borderSpecification == nil && intent.borderColor == nil && intent.borderArgumentTokenIDs.isEmpty)),
                      DisplayColor.parse(intent.specification) == intent.color else {
                    throw ContractError.invalid("Presentation scope requires authenticated source and a selected color")
                }
            }
            try W24Contract.validateRelation(node,in:draft,authenticatedMacro:authenticatedMacro)
            guard node.origin.spans.count <= budgets.tokens,
                  node.origin.expansions.count <= budgets.expansionSteps else {
                throw ContractError.limitExceeded("origin records")
            }
            guard nodes.updateValue(node, forKey: node.id) == nil else {
                throw ContractError.invalid("Duplicate notation node ID")
            }
            try draft.sources.validate(node.origin, allowGeneratedRelation: authenticatedMacro && sharedV15Producer)
            guard operators || !node.origin.expansions.contains(where: { $0.operatorDefinition != nil }) else {
                throw ContractError.invalid("Operator expansion requires schema5")
            }
            guard operators || (node.operatorIntent == nil && node.delimiterIntent == nil && node.fenceIntent == nil
                && node.operatorNameAtom == nil && node.glueIntent == nil) else {
                throw ContractError.invalid("Operator/delimiter metadata requires schema5")
            }
            guard fonts || !node.origin.expansions.contains(where: { $0.fontDefinition != nil }) else {
                throw ContractError.invalid("Font companion requires schema4")
            }
            guard node.coreText == nil || (symbols && node.compatibilityFace != nil && node.coreText?.isEmpty == false) else {
                throw ContractError.invalid("Semantic Core text requires explicit versioned symbol intent")
            }
            if let face = node.compatibilityFace {
                guard case .atom(let text, let role, let atomClass, let variant) = node.kind,
                      (symbols ? SymbolAtomContract.admits(text: text, role: role, atomClass: atomClass,
                          variant: variant, compatibilityFace: face, coreText: node.coreText)
                        : face.admits(text: text, role: role, atomClass: atomClass, variant: variant)) else {
                    throw ContractError.invalid("Invalid explicit compatibility atom face")
                }
            }
            guard fonts || (node.fontScope == nil && node.mathStyle == nil && node.atomClassOverride == nil && node.fontRecipe == nil) else {
                throw ContractError.invalid("Font/style metadata requires schema4")
            }
            if node.fontScope != nil {
                switch node.kind {
                case .row, .group: break
                default: throw ContractError.invalid("Font scope requires a typed body boundary")
                }
            }
            if let override = node.atomClassOverride {
                let stacked = authenticatedMacro && sharedV15Producer && node.fontScope == nil && node.origin.recipeID == "macro-stacked-class"
                let arrow = authenticatedMacro && sharedV15Producer && node.stretchArrowIntent != nil && node.origin.recipeID == "macro-stretch-arrow"
                guard (node.fontScope == .boldSymbol || stacked || arrow), [.ordinary, .binary, .relation].contains(override) else {
                    throw ContractError.invalid("Unadmitted outer atom-class override")
                }
            }
            if let arrow = node.stretchArrowIntent {
                guard authenticatedMacro && sharedV15Producer, node.atomClassOverride == .relation,
                      node.origin.recipeID == "macro-stretch-arrow", case .row(let children) = node.kind,
                      children.count == (arrow.hasLower ? 2 : 1), node.stackedAttachmentIntent == nil else {
                    throw ContractError.invalid("Invalid labelled stretch arrow")
                }
            }
            if let intent = node.stackedAttachmentIntent {
                guard authenticatedMacro && sharedV15Producer,
                      [.ordinary, .binary, .relation].contains(intent.atomClass),
                      case .scripts(_, let lower, let upper, .limits) = node.kind,
                      (intent.command == .underset ? (lower != nil && upper == nil) : (lower == nil && upper != nil)),
                      (intent.command != .stackrel || intent.atomClass == .relation),
                      node.origin.recipeID == "macro-stacked:" + intent.command.rawValue else {
                    throw ContractError.invalid("Invalid stacked attachment")
                }
            }
            if let recipe = node.fontRecipe {
                guard fonts, FontStyleContract.admits(recipe), node.compatibilityFace == nil, node.coreText == nil,
                      case .atom(let text, let role, let atomClass, _) = node.kind,
                      text.utf8.elementsEqual(recipe.physicalText.utf8), role == recipe.source.role,
                      atomClass == recipe.source.atomClass else {
                    throw ContractError.invalid("Unknown or mismatched finite font recipe")
                }
            }
            for expansion in node.origin.expansions {
                if let definition = expansion.pinnedDefinition {
                    guard definition.coreText == nil || features else {
                        throw ContractError.invalid("Logical dotless alias requires the explicit feature contract")
                    }
                    if let recipe = node.fontRecipe {
                        guard recipe.source.compatibilityFace == definition.compatibilityFace, recipe.source.coreText == definition.coreText,
                              recipe.source.text.utf8.elementsEqual(definition.text.utf8), recipe.source.role == .identifier,
                              recipe.source.atomClass == .ordinary, recipe.source.variant == definition.variant else {
                            throw ContractError.invalid("Font recipe lost original pinned alias semantics")
                        }
                    } else {
                        guard node.compatibilityFace == definition.compatibilityFace, node.coreText == definition.coreText,
                              case .atom(let text, let role, let atomClass, let variant) = node.kind,
                              text == definition.text, role == .identifier, atomClass == .ordinary,
                              variant == definition.variant else {
                            throw ContractError.invalid("Pinned alias atom differs from its finite definition")
                        }
                    }
                }
            }
            switch node.kind {
            case .table(let rows, let intent):
                guard tables else { throw ContractError.invalid("Table requires schema6") }
                try TableContract.validate(rows: rows, intent: intent, budgets: budgets)
            case .atom(let text, _, _, _):
                guard !text.isEmpty else { throw ContractError.invalid("Empty atom") }
            case .largeOperator(let symbolID, let text, _):
                guard !symbolID.isEmpty, !text.isEmpty else { throw ContractError.invalid("Empty operator") }
            case .scripts(_, nil, nil, _):
                throw ContractError.invalid("Script attachment has no attachment")
            default: break
            }
        }
        guard nodes[draft.root] != nil else { throw ContractError.invalid("Missing notation root") }
        var parents = Set<NodeID>()
        for node in draft.nodes {
            guard node.kind.children.count <= budgets.nodes else { throw ContractError.limitExceeded("children") }
            for child in node.kind.children {
                guard nodes[child] != nil else { throw ContractError.invalid("Dangling notation child") }
                guard child != draft.root, parents.insert(child).inserted else {
                    throw ContractError.invalid("Notation containment is cyclic or has shared children")
                }
            }
        }
        var stack: [(NodeID, Int, MathAlphabet?)] = [(draft.root, 1, nil)]
        var visited = Set<NodeID>()
        while let (id, depth, inheritedAlphabet) = stack.popLast() {
            guard visited.insert(id).inserted else { throw ContractError.invalid("Notation cycle") }
            guard depth <= budgets.depth else { throw ContractError.limitExceeded("depth") }
            if let node = nodes[id] {
                let alphabet = node.fontScope ?? inheritedAlphabet
                if fonts, case .atom = node.kind, let alphabet,
                   !(authenticatedMacro && sharedV15Producer && node.textIntent?.leafContent != nil),
                   !(operators && (node.operatorNameAtom != nil || node.delimiterIntent != nil
                    || (node.negatedRelationIntent != nil && draft.registry == (try? W24Contract.sourceRegistry)))) {
                    guard let recipe = node.fontRecipe,
                          recipe.requestedAlphabet == alphabet || (recipe.sourceKind == .wideLiteral && recipe.requestedAlphabet == nil) else {
                        throw ContractError.invalid("Font scope contains an unresolved or wrong-alphabet atom")
                    }
                }
                let cellAlphabet: MathAlphabet?
                if case .table = node.kind { cellAlphabet = nil }
                else if node.textIntent?.isMathTransition == true { cellAlphabet = nil }
                else { cellAlphabet = alphabet }
                for child in node.kind.children { stack.append((child, depth + 1, cellAlphabet)) }
            }
        }
        guard visited.count == nodes.count else { throw ContractError.invalid("Unreachable notation nodes") }
        for node in draft.nodes where node.origin.recipeID == "macro-stacked-class" {
            guard authenticatedMacro && sharedV15Producer, case .row(let children) = node.kind, children.count == 1,
                  let child = nodes[children[0]], let attachment = child.stackedAttachmentIntent,
                  node.atomClassOverride == attachment.atomClass, node.origin.spans == child.origin.spans else {
                throw ContractError.invalid("Stacked attachment class wrapper differs from its child")
            }
        }
        if operators { try OperatorDelimiterContract.validate(draft, budgets: budgets) }
        if tables { try TableContract.validate(draft, budgets: budgets, authenticatedMacro: authenticatedMacro) }
        try AuthoringContract.validate(draft, budgets: budgets, authenticatedMacro: authenticatedMacro)
        try FeatureContract.validate(draft, budgets: budgets)
        try RawDataContract.validate(draft, budgets: budgets)
        let authoringOrigins: [NotationOrigin] = authoring ? draft.nodes.flatMap { node -> [NotationOrigin] in
            guard case .table(_, let intent) = node.kind else { return [] }
            let a = intent.authoring
            return (a?.rowDistances.map(\.origin) ?? []) + (a?.horizontalRules.map(\.origin) ?? [])
                + (a?.verticalRules.map(\.origin) ?? []) + (intent.displayProvenance?.alignmentPairArgument.map { [$0] } ?? [])
                + (intent.stretch.map { [$0.origin] } ?? []) + intent.ignoredDisplayBreaks.compactMap(\.sizeOrigin)
        } : []
        let featureOrigins: [NotationOrigin] = features ? draft.nodes.flatMap { node -> [NotationOrigin] in
            guard let fraction = node.generalizedFractionIntent else { return [] }
            return (fraction.thicknessOrigin.map { [$0] } ?? []) + (fraction.provenance?.arguments.map(\.origin) ?? [])
        } : []
        let expansions = draft.nodes.flatMap { $0.origin.expansions } + authoringOrigins.flatMap(\.expansions) + featureOrigins.flatMap(\.expansions)
        let pinned = Set(expansions.compactMap(\.pinnedDefinition))
        let fontDefinitions = Set(expansions.compactMap(\.fontDefinition))
        let operatorDefinitions = Set(expansions.compactMap(\.operatorDefinition))
        let invocations = Set(expansions.filter { $0.pinnedDefinition != nil || $0.fontDefinition != nil || $0.operatorDefinition != nil })
        let helperSteps = invocations.reduce(0) { $0 + ($1.operatorDefinition?.helpers.count ?? 0) }
        let substackSteps = draft.nodes.filter { $0.origin.recipeID == AuthoringContract.substackRecipeID }.count
        let featureSteps = draft.nodes.filter { $0.decorationIntent != nil || $0.generalizedFractionIntent != nil }.count
        guard invocations.count + helperSteps + substackSteps + featureSteps
            + draft.nodes.filter({ $0.rawDataAnnotation != nil }).count <= budgets.expansionSteps else { throw ContractError.limitExceeded("built-in expansions") }
        // Each relation occurrence pays its full immutable closure; definition
        // bytes are deduplicated by independent canonical source key per call.
        let oldWork = invocations.count + helperSteps + substackSteps + featureSteps
            + draft.nodes.filter({ $0.rawDataAnnotation != nil }).count
        var remainingRelationWork = budgets.expansionSteps - oldWork
        var relationSources: [SourceKey: SourceDocument] = [:]
        for relation in expansions.compactMap(\.relationDefinition) {
            guard relation.expansionSteps <= remainingRelationWork else { throw ContractError.limitExceeded("relation expansions") }
            remainingRelationWork -= relation.expansionSteps
            for source in relation.definitionSources {
                if let previous = relationSources[source.key] {
                    guard previous == source else { throw ContractError.invalid("Conflicting relation helper source bytes") }
                } else { relationSources[source.key] = source }
            }
        }
        let sourceBytes = ([draft.sources.primary] + draft.sources.definitions).reduce(0) { $0 + $1.text.utf8.count }
        guard operatorDefinitions.reduce(fontDefinitions.reduce(pinned.reduce(sourceBytes, { $0 + $1.replacement.text.utf8.count }), { $0 + $1.replacement.text.utf8.count }), { $0 + $1.replacement.text.utf8.count }) <= budgets.sourceBytes else {
            throw ContractError.limitExceeded("built-in definition bytes")
        }
        let oldDefinitionBytes = operatorDefinitions.reduce(fontDefinitions.reduce(pinned.reduce(sourceBytes, { $0 + $1.replacement.text.utf8.count }), { $0 + $1.replacement.text.utf8.count }), { $0 + $1.replacement.text.utf8.count })
        var remainingRelationBytes = budgets.sourceBytes - oldDefinitionBytes
        for source in relationSources.values {
            guard source.text.utf8.count <= remainingRelationBytes else { throw ContractError.limitExceeded("relation definition bytes") }
            remainingRelationBytes -= source.text.utf8.count
        }
        if authenticatedText { try TextCompilationContract.validate(draft, budgets: budgets, sharedMacro: sharedProducer) }
        self.schemaVersion = authenticatedMacro ? (sharedV15Producer ? MacroCompilationContract.sharedV15NotationSchemaVersion : sharedV14Producer ? MacroCompilationContract.sharedV14NotationSchemaVersion : sharedV13Producer ? MacroCompilationContract.sharedV13NotationSchemaVersion : sharedV12Producer ? MacroCompilationContract.sharedV12NotationSchemaVersion : sharedV11Producer ? MacroCompilationContract.sharedV11NotationSchemaVersion : sharedV10Producer ? MacroCompilationContract.sharedV10NotationSchemaVersion : sharedV9Producer ? MacroCompilationContract.sharedV9NotationSchemaVersion : sharedV8Producer ? MacroCompilationContract.sharedV8NotationSchemaVersion : sharedV7Producer ? MacroCompilationContract.sharedV7NotationSchemaVersion : sharedV6Producer ? MacroCompilationContract.sharedV6NotationSchemaVersion : sharedV5Producer ? MacroCompilationContract.sharedV5NotationSchemaVersion : sharedV4Producer ? MacroCompilationContract.sharedV4NotationSchemaVersion : sharedV3Producer ? MacroCompilationContract.sharedV3NotationSchemaVersion : sharedV2Producer ? MacroCompilationContract.sharedV2NotationSchemaVersion : sharedProducer ? MacroCompilationContract.sharedNotationSchemaVersion : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.builtinsCompilerProducer) ? MacroCompilationContract.builtinsNotationSchemaVersion : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.definitionsV2CompilerProducer) ? MacroCompilationContract.definitionsV2NotationSchemaVersion : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.definitionsCompilerProducer) ? MacroCompilationContract.definitionsNotationSchemaVersion : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.structuresV2CompilerProducer) ? MacroCompilationContract.structuresV2NotationSchemaVersion : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.structuresCompilerProducer) ? MacroCompilationContract.structuresNotationSchemaVersion : draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.scriptsCompilerProducer) ? MacroCompilationContract.scriptsNotationSchemaVersion : MacroCompilationContract.notationSchemaVersion) : authenticatedText ? (draft.sources.primary.profile == .katex0191TextV4 ? TextCompilationContract.expandedNotationSchemaVersion : draft.sources.primary.profile == .katex0191TextV3 ? TextCompilationContract.accentNotationSchemaVersion : draft.sources.primary.profile == .katex0191TextV2 ? TextCompilationContract.unicodeNotationSchemaVersion : TextCompilationContract.notationSchemaVersion) : draft.registry == (try W24Contract.sourceRegistry) ? W24Contract.notationSchemaVersion : features ? FeatureContract.schemaVersion : authoring ? AuthoringContract.schemaVersion : tables ? TableContract.schemaVersion : operators ? OperatorDelimiterContract.schemaVersion : fonts ? FontStyleContract.schemaVersion : symbols ? SymbolAtomContract.schemaVersion
            : (draft.nodes.contains { $0.compatibilityFace != nil } || !pinned.isEmpty
                ? GreekAtomContract.schemaVersion : EngineContract.schemaVersion)
        self.draft = draft; self.budgets = budgets
    }

    private enum CodingKeys: String, CodingKey { case schemaVersion, draft, budgets }
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decode(Int.self, forKey: .schemaVersion)
        guard version == EngineContract.schemaVersion || version == GreekAtomContract.schemaVersion
            || version == SymbolAtomContract.schemaVersion || version == FontStyleContract.schemaVersion || version == OperatorDelimiterContract.schemaVersion
            || version == TableContract.schemaVersion || version == AuthoringContract.schemaVersion
            || version == FeatureContract.schemaVersion || version == W24Contract.notationSchemaVersion else {
            throw ContractError.invalid("Unsupported notation schema")
        }
        try self.init(container.decode(NotationDraft.self, forKey: .draft),
                      budgets: container.decode(EngineBudgets.self, forKey: .budgets))
        guard schemaVersion == version else { throw ContractError.invalid("Notation schema does not match atom extension") }
    }
}

public struct CompileRequest: Codable, Hashable, Sendable {
    public let sources: SourceArchive
    public let registry: RegistryIdentity
    public let mode: MathMode
    public let budgets: EngineBudgets
    public let startingEquationNumber: Int?
    public let equationTagsOnLeft: Bool?
    public init(sources: SourceArchive, registry: RegistryIdentity, mode: MathMode,
                budgets: EngineBudgets = .init(), startingEquationNumber: Int? = nil, equationTagsOnLeft: Bool? = nil) throws {
        try sources.validate(budgets: budgets)
        guard startingEquationNumber.map({ $0 > 0 }) ?? true else { throw ContractError.invalid("Starting equation number must be positive") }
        self.sources = sources; self.registry = registry; self.mode = mode; self.budgets = budgets
        self.startingEquationNumber = startingEquationNumber; self.equationTagsOnLeft = equationTagsOnLeft
    }
    private enum CodingKeys: String, CodingKey { case sources, registry, mode, budgets, startingEquationNumber, equationTagsOnLeft }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(sources: c.decode(SourceArchive.self, forKey: .sources),
                      registry: c.decode(RegistryIdentity.self, forKey: .registry),
                      mode: c.decode(MathMode.self, forKey: .mode),
                      budgets: c.decode(EngineBudgets.self, forKey: .budgets),
                      startingEquationNumber: c.decodeIfPresent(Int.self, forKey: .startingEquationNumber),
                      equationTagsOnLeft: c.decodeIfPresent(Bool.self, forKey: .equationTagsOnLeft))
    }
}

public enum CompileOutcome: Codable, Hashable, Sendable {
    case notRun
    case compiled(ValidatedNotationDocument)
    case rejected([Diagnostic])
}
