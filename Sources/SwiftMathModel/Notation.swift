import Foundation

package enum AtomClass: String, Codable, Hashable, Sendable {
    case ordinary, binary, relation, open, close, punctuation, inner, `operator`
}
package enum MathVariant: String, Codable, Hashable, Sendable { case normal, italic, bold, boldItalic }
package enum AtomRole: String, Codable, Hashable, Sendable { case identifier, number, symbol, text }
package enum LimitsPolicy: String, Codable, Hashable, Sendable { case display, always, never }
package enum AttachmentPlacement: String, Codable, Hashable, Sendable { case side, operatorDefault, limits }
extension MathStyle {
    /// The argument of \mathchoice that this style picks.
    package var mathChoiceIndex: Int {
        switch self { case .display: 0; case .text: 1; case .script: 2; case .scriptScript: 3 }
    }
}
package enum FractionStyle: String, Codable, Hashable, Sendable { case inherited, display, text }

/// Closed first-slice vocabulary. Extension requires a new contract revision and backend dispositions.
package enum NotationKind: Codable, Hashable, Sendable {
    case atom(text: String, role: AtomRole, atomClass: AtomClass, variant: MathVariant)
    case row([NodeID])
    case group(NodeID)
    case fraction(numerator: NodeID, denominator: NodeID, style: FractionStyle, bar: Bool)
    case radical(radicand: NodeID, index: NodeID?)
    case scripts(base: NodeID, lower: NodeID?, upper: NodeID?, placement: AttachmentPlacement)
    case largeOperator(symbolID: String, text: String, limits: LimitsPolicy)
    case table(rows: [[NodeID]], intent: TableIntent)

    package var children: [NodeID] {
        switch self {
        case .atom, .largeOperator: []
        case .row(let children): children
        case .table(let rows, _): rows.flatMap { $0 }
        case .group(let body): [body]
        case .fraction(let numerator, let denominator, _, _): [numerator, denominator]
        case .radical(let radicand, let index): [radicand] + (index.map { [$0] } ?? [])
        case .scripts(let base, let lower, let upper, _):
            [base] + (lower.map { [$0] } ?? []) + (upper.map { [$0] } ?? [])
        }
    }
}

/// KaTeX's box commands (src/functions/phantom.js, smash.js, lap.js).
package enum BoxIntent: Codable, Hashable, Sendable {
    /// Measured like its body, drawn invisibly; its atoms keep their spacing.
    case phantom
    /// The body's width, no height or depth, drawn invisibly.
    case horizontalPhantom
    /// The body's height and depth, no width, drawn invisibly.
    case verticalPhantom
    /// Drawn, with no height and/or no depth.
    case smash(height: Bool, depth: Bool)
    /// Drawn with no width, overlapping the material to its side.
    case lap(LapAlignment)
    /// KaTeX's enclose.ts boxes: \fbox (ruled), \colorbox (background) and
    /// \fcolorbox (both); a nil border paints the rule in the current color.
    case framed(background: MathColor?, ruled: Bool, border: MathColor?)
    /// KaTeX's enclose.ts strokes over or around the body. A character box
    /// (one character, through one-element groups, colors and fonts) pads
    /// \cancel's strokes vertically instead of horizontally.
    case enclosed(EncloseNotation, characterBox: Bool)
    /// KaTeX's raisebox.js: the body shifted up by a length.
    case raised(FeatureLength)
    /// KaTeX's vcenter.js: the body centered on the math axis.
    case verticallyCentered
    /// KaTeX's pmb.js: the body with a slightly offset copy, a poor man's
    /// bold; the class is the binrel class of the argument.
    case shadowed(AtomClass)
    /// KaTeX's reflectbox.ts: the body mirrored left to right in its own box.
    case reflected

    /// The boxes whose argument KaTeX reads as an hbox: text in \textstyle.
    package var readsHboxArgument: Bool {
        switch self {
        case .framed, .raised, .enclosed(.actuarial, _): return true
        default: return false
        }
    }
}

/// The enclose.ts notations, named by their MathML menclose notation.
package enum EncloseNotation: String, Codable, Hashable, Sendable {
    /// \cancel: one stroke, bottom left to top right.
    case upDiagonalStrike = "updiagonalstrike"
    /// \bcancel: one stroke, top left to bottom right.
    case downDiagonalStrike = "downdiagonalstrike"
    /// \xcancel: both strokes.
    case crossStrike = "updiagonalstrike downdiagonalstrike"
    /// \sout: a rule through the middle of the x-height.
    case horizontalStrike = "horizontalstrike"
    /// \angl: the actuarial angle, a rule above and to the right.
    case actuarial
    /// \phase: the phasor angle under and before the body.
    case phasorAngle = "phasorangle"
}

package enum LapAlignment: String, Codable, Hashable, Sendable {
    /// \mathllap: the body ends at the current point.
    case left
    /// \mathrlap: the body starts at the current point.
    case right
    /// \mathclap: the body is centred on the current point.
    case center
}

package struct NotationNode: Codable, Hashable, Sendable {
    package let id: NodeID
    package let kind: NotationKind
    package let origin: NotationOrigin
    package let compatibilityFace: KaTeXAtomFace?
    package let coreText: String?
    package let fontScope: MathAlphabet?
    package let mathStyle: MathStyle?
    /// A sizing command's size for this row and everything inside it.
    package let mathSize: MathSize?
    /// A box command's change to how its group body is measured and drawn.
    package let boxIntent: BoxIntent?
    /// An extensible arrow: a `.scripts` node whose base is an empty row.
    package let arrow: ExtensibleArrow?
    /// \overset, \underset or \stackrel: a classed `.limits` script.
    package let stacked: StackedScript?
    /// KaTeX's kern.ts (\kern, \mkern, \hskip, \mskip) and its spacing
    /// glyphs (\ , \space, \nobreakspace) as an empty row.
    package let kern: MathKern?
    package let rule: RuleIntent?
    /// KaTeX's mathchoice.ts: a row of four arguments of which the current
    /// style picks one, transparent to the surrounding spacing.
    package let mathChoice: Bool?
    /// A color command's paint for this row and everything inside it.
    package let color: MathColor?
    /// KaTeX's href.ts: a trusted link's target for this row; MathML only.
    package let link: String?
    package let atomClassOverride: AtomClass?
    package let fontRecipe: FontAtomRecipe?
    package let operatorIntent: OperatorIntent?
    package let delimiterIntent: DelimiterIntent?
    package let fenceIntent: FenceIntent?
    package let operatorNameAtom: OperatorNameAtomIntent?
    package let glueIntent: MathGlueIntent?
    package let spaceIntent: ExplicitSpaceIntent?
    package let decorationIntent: DecorationIntent?
    package let generalizedFractionIntent: GeneralizedFractionIntent?
    package let negatedRelationIntent: NegatedRelationIntent?
    package let textIntent: TextNodeIntent?
    package init(id: NodeID, kind: NotationKind, origin: NotationOrigin, compatibilityFace: KaTeXAtomFace? = nil, coreText: String? = nil,
                fontScope: MathAlphabet? = nil, mathStyle: MathStyle? = nil,
                atomClassOverride: AtomClass? = nil, fontRecipe: FontAtomRecipe? = nil,
                operatorIntent: OperatorIntent? = nil, delimiterIntent: DelimiterIntent? = nil,
                fenceIntent: FenceIntent? = nil, operatorNameAtom: OperatorNameAtomIntent? = nil,
                glueIntent: MathGlueIntent? = nil, spaceIntent: ExplicitSpaceIntent? = nil,
                decorationIntent: DecorationIntent? = nil, generalizedFractionIntent: GeneralizedFractionIntent? = nil,
                negatedRelationIntent: NegatedRelationIntent? = nil,
                textIntent: TextNodeIntent? = nil, mathSize: MathSize? = nil, boxIntent: BoxIntent? = nil,
                color: MathColor? = nil, arrow: ExtensibleArrow? = nil, stacked: StackedScript? = nil, kern: MathKern? = nil, rule: RuleIntent? = nil, mathChoice: Bool? = nil, link: String? = nil) {
        self.link = link
        self.mathSize = mathSize; self.boxIntent = boxIntent; self.color = color; self.arrow = arrow; self.stacked = stacked; self.kern = kern; self.rule = rule; self.mathChoice = mathChoice
        self.id = id; self.kind = kind; self.origin = origin; self.compatibilityFace = compatibilityFace
        self.coreText = coreText
        self.fontScope = fontScope; self.mathStyle = mathStyle
        self.atomClassOverride = atomClassOverride; self.fontRecipe = fontRecipe
        self.operatorIntent = operatorIntent; self.delimiterIntent = delimiterIntent; self.fenceIntent = fenceIntent
        self.operatorNameAtom = operatorNameAtom; self.glueIntent = glueIntent; self.spaceIntent = spaceIntent
        self.decorationIntent = decorationIntent; self.generalizedFractionIntent = generalizedFractionIntent
        self.negatedRelationIntent = negatedRelationIntent
        self.textIntent = textIntent
    }
}

package enum NotationProducer: Codable, Hashable, Sendable {
    case compatibilityCompiler(revision: String)
    case manualContractFixture(id: String)
}

/// Construction input; it cannot be passed to layout/export as validated notation.
package struct NotationDraft: Codable, Hashable, Sendable {
    package let sources: SourceArchive
    package let registry: RegistryIdentity
    package let mode: MathMode
    package let producer: NotationProducer
    package let root: NodeID
    package let nodes: [NotationNode]
    package let atomContractRevision: String?
    /// The render options' layout settings; nil when they are the standard ones.
    package let settings: LayoutSettings?
    package init(sources: SourceArchive, registry: RegistryIdentity, mode: MathMode,
                producer: NotationProducer, root: NodeID, nodes: [NotationNode], atomContractRevision: String? = nil,
                settings: LayoutSettings? = nil) {
        self.sources = sources; self.registry = registry; self.mode = mode
        self.producer = producer; self.root = root; self.nodes = nodes
        self.atomContractRevision = atomContractRevision
        self.settings = settings == .standard ? nil : settings
    }
}

/// Structural admission only. B owns syntax lowering and normalization, C owns geometry.
/// Schema 1 containment is a rooted tree: shared children and unreachable nodes are rejected.
package struct ValidatedNotationDocument: Codable, Hashable, Sendable {
    package let schemaVersion: Int
    package let draft: NotationDraft
    package let budgets: EngineBudgets

    package init(_ draft: NotationDraft, budgets: EngineBudgets = .init()) throws {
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
            try SourceContract.validateRelation(node,in:draft)
            guard node.origin.spans.count <= budgets.tokens,
                  node.origin.expansions.count <= budgets.expansionSteps else {
                throw ContractError.limitExceeded("origin records")
            }
            guard nodes.updateValue(node, forKey: node.id) == nil else {
                throw ContractError.invalid("Duplicate notation node ID")
            }
            try draft.sources.validate(node.origin)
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
            guard fonts || (node.fontScope == nil && node.mathStyle == nil && node.mathSize == nil
                            && node.atomClassOverride == nil && node.fontRecipe == nil) else {
                throw ContractError.invalid("Font/style metadata requires schema4")
            }
            if node.mathSize != nil {
                guard case .row = node.kind, node.mathStyle == nil else {
                    throw ContractError.invalid("A size applies to a row without its own style")
                }
            }
            if node.color != nil {
                guard case .row(let children) = node.kind, children.count == 1, node.mathStyle == nil, node.mathSize == nil,
                      node.fontScope == nil, node.textIntent == nil else {
                    throw ContractError.invalid("A color applies to a one-body row")
                }
            }
            if let link = node.link {
                guard case .row(let children) = node.kind, children.count == 1, node.color == nil, node.mathStyle == nil,
                      node.mathSize == nil, node.fontScope == nil, node.textIntent == nil, !link.isEmpty,
                      link.utf8.count <= budgets.sourceBytes else {
                    throw ContractError.invalid("A link applies to a one-body row")
                }
            }
            if node.boxIntent != nil {
                guard case .group = node.kind, node.decorationIntent == nil, node.textIntent == nil,
                      node.fontScope == nil, node.mathStyle == nil, node.operatorIntent == nil else {
                    throw ContractError.invalid("A box command applies to a plain group")
                }
            }
            if let arrow = node.arrow, arrow.isVertical {
                guard case .scripts(let base, _, _, .side) = node.kind,
                      (nodes[base] ?? draft.nodes.first(where: { $0.id == base }))?.delimiterIntent != nil,
                      node.decorationIntent == nil, node.operatorIntent == nil, node.mathStyle == nil else {
                    throw ContractError.invalid("A vertical diagram arrow is a delimiter with side labels")
                }
            } else if node.arrow != nil {
                guard case .scripts(let base, _, .some, .limits) = node.kind, case .row(let empty)? = (nodes[base] ?? draft.nodes.first(where: { $0.id == base }))?.kind,
                      empty.isEmpty, node.decorationIntent == nil, node.operatorIntent == nil, node.mathStyle == nil else {
                    throw ContractError.invalid("An extensible arrow is a limits script over an empty base")
                }
            }
            if let choice = node.mathChoice {
                guard choice, case .row(let children) = node.kind, children.count == 4, node.kern == nil, node.rule == nil,
                      node.spaceIntent == nil, node.glueIntent == nil, node.atomClassOverride == nil, node.fenceIntent == nil else {
                    throw ContractError.invalid("A math choice is one row of four alternatives")
                }
            }
            if node.rule != nil {
                guard case .row(let children) = node.kind, children.isEmpty, node.kern == nil, node.spaceIntent == nil,
                      node.glueIntent == nil, node.atomClassOverride == nil else {
                    throw ContractError.invalid("A rule is one empty row")
                }
            }
            if node.kern != nil {
                guard case .row(let children) = node.kind, children.isEmpty, node.spaceIntent == nil, node.glueIntent == nil,
                      node.atomClassOverride == nil, node.color == nil else {
                    throw ContractError.invalid("A kern is one empty row")
                }
            }
            if node.stacked != nil {
                guard case .scripts(_, let lower, let upper, .limits) = node.kind, (lower == nil) != (upper == nil),
                      node.atomClassOverride != nil, node.arrow == nil, node.operatorIntent == nil else {
                    throw ContractError.invalid("A stacked script is one classed limits script")
                }
            }
            if node.fontScope != nil {
                switch node.kind {
                case .row, .group: break
                default: throw ContractError.invalid("Font scope requires a typed body boundary")
                }
            }
            if let override = node.atomClassOverride {
                if node.stacked == nil, node.fontScope != .boldSymbol {
                    // KaTeX's mclass: a typed row that keeps its body's own spacing.
                    guard node.fontScope == nil, override != .operator, case .row(let body) = node.kind, body.count == 1 else {
                        throw ContractError.invalid("A class override is a bold-symbol scope, a stacked script or one classed row")
                    }
                } else {
                    guard [.ordinary, .binary, .relation].contains(override) else {
                        throw ContractError.invalid("Only finite bold-symbol outer class override is admitted")
                    }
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
                   !(operators && (node.operatorNameAtom != nil || node.delimiterIntent != nil
                    || (node.negatedRelationIntent != nil && draft.registry == (try? SourceContract.sourceRegistry)))) {
                    // \mathrm leaves an atom of KaTeX's Main-Regular as it is.
                    if node.fontRecipe == nil, alphabet == .roman, case .atom(_, let role, _, let variant) = node.kind,
                       FontStyleContract.isRomanAlready(role: role, variant: variant, face: node.compatibilityFace) { continue }
                    guard let recipe = node.fontRecipe,
                          recipe.requestedAlphabet == alphabet || (recipe.sourceKind == .wideLiteral && recipe.requestedAlphabet == nil) else {
                        throw ContractError.invalid("Font scope contains an unresolved or wrong-alphabet atom")
                    }
                }
                let cellAlphabet: MathAlphabet?
                // Table cells and text start without the math font: text in
                // \mathbf{…} is plain text, as in KaTeX.
                if case .table = node.kind { cellAlphabet = nil }
                else if node.textIntent?.scopeContent != nil { cellAlphabet = nil } else { cellAlphabet = alphabet }
                for child in node.kind.children { stack.append((child, depth + 1, cellAlphabet)) }
            }
        }
        guard visited.count == nodes.count else { throw ContractError.invalid("Unreachable notation nodes") }
        if operators { try OperatorDelimiterContract.validate(draft, budgets: budgets) }
        if tables { try TableContract.validate(draft, budgets: budgets) }
        try AuthoringContract.validate(draft, budgets: budgets)
        try FeatureContract.validate(draft, budgets: budgets)
        let authoringOrigins: [NotationOrigin] = authoring ? draft.nodes.flatMap { node -> [NotationOrigin] in
            guard case .table(_, let intent) = node.kind else { return [] }
            let a = intent.authoring
            return (a?.rowDistances.map(\.origin) ?? []) + (a?.horizontalRules.map(\.origin) ?? [])
                + (a?.verticalRules.map(\.origin) ?? []) + (intent.displayProvenance?.alignmentPairArgument.map { [$0] } ?? [])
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
        guard invocations.count + helperSteps + substackSteps + featureSteps <= budgets.expansionSteps else { throw ContractError.limitExceeded("built-in expansions") }
        // Each relation occurrence pays its full immutable closure; definition
        // bytes are deduplicated by independent canonical source key per call.
        let oldWork = invocations.count + helperSteps + substackSteps + featureSteps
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
        self.schemaVersion = draft.registry == (try SourceContract.sourceRegistry) ? SourceContract.notationSchemaVersion : features ? FeatureContract.schemaVersion : authoring ? AuthoringContract.schemaVersion : tables ? TableContract.schemaVersion : operators ? OperatorDelimiterContract.schemaVersion : fonts ? FontStyleContract.schemaVersion : symbols ? SymbolAtomContract.schemaVersion
            : (draft.nodes.contains { $0.compatibilityFace != nil } || !pinned.isEmpty
                ? GreekAtomContract.schemaVersion : EngineContract.schemaVersion)
        self.draft = draft; self.budgets = budgets
    }

    private enum CodingKeys: String, CodingKey { case schemaVersion, draft, budgets }
    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decode(Int.self, forKey: .schemaVersion)
        guard version == EngineContract.schemaVersion || version == GreekAtomContract.schemaVersion
            || version == SymbolAtomContract.schemaVersion || version == FontStyleContract.schemaVersion || version == OperatorDelimiterContract.schemaVersion
            || version == TableContract.schemaVersion || version == AuthoringContract.schemaVersion
            || version == FeatureContract.schemaVersion || version == SourceContract.notationSchemaVersion else {
            throw ContractError.invalid("Unsupported notation schema")
        }
        try self.init(container.decode(NotationDraft.self, forKey: .draft),
                      budgets: container.decode(EngineBudgets.self, forKey: .budgets))
        guard schemaVersion == version else { throw ContractError.invalid("Notation schema does not match atom extension") }
    }
}

package struct CompileRequest: Codable, Hashable, Sendable {
    package let sources: SourceArchive
    package let registry: RegistryIdentity
    package let mode: MathMode
    package let budgets: EngineBudgets
    /// Macros from the render options, expanded like KaTeX's builtins.
    package let macros: [String: String]
    /// The render options' trust policy and error colour (`#rrggbb`), for
    /// the commands that need trust.
    package let trust: TrustPolicy
    package let errorColor: String
    /// The render options' layout settings, for the notation to carry.
    package let layout: LayoutSettings
    /// KaTeX's maxExpand; Int.max when unlimited.
    package let maxExpand: Int
    /// KaTeX's globalGroup.
    package let globalGroup: Bool
    package init(sources: SourceArchive, registry: RegistryIdentity, mode: MathMode,
                budgets: EngineBudgets = .init(), macros: [String: String] = [:],
                trust: TrustPolicy = .none, errorColor: String = "#cc0000", layout: LayoutSettings = .standard,
                maxExpand: Int = 1_000, globalGroup: Bool = false) throws {
        guard maxExpand >= 0 else { throw ContractError.invalid("maxExpand must not be negative") }
        try sources.validate(budgets: budgets)
        guard macros.reduce(0, { $0 + $1.key.utf8.count + $1.value.utf8.count }) <= budgets.sourceBytes else {
            throw ContractError.limitExceeded("macro bytes")
        }
        self.sources = sources; self.registry = registry; self.mode = mode; self.budgets = budgets
        self.macros = macros
        guard let color = RenderOptions.hexColor(errorColor) else { throw ContractError.invalid("errorColor is not #rgb or #rrggbb") }
        self.trust = trust; self.errorColor = color; self.layout = layout
        self.maxExpand = maxExpand; self.globalGroup = globalGroup
    }
    private enum CodingKeys: String, CodingKey { case sources, registry, mode, budgets, macros, trust, errorColor, layout, maxExpand, globalGroup }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(sources: c.decode(SourceArchive.self, forKey: .sources),
                      registry: c.decode(RegistryIdentity.self, forKey: .registry),
                      mode: c.decode(MathMode.self, forKey: .mode),
                      budgets: c.decode(EngineBudgets.self, forKey: .budgets),
                      macros: c.decodeIfPresent([String: String].self, forKey: .macros) ?? [:],
                      trust: c.decodeIfPresent(TrustPolicy.self, forKey: .trust) ?? .none,
                      errorColor: c.decodeIfPresent(String.self, forKey: .errorColor) ?? "#cc0000",
                      layout: c.decodeIfPresent(LayoutSettings.self, forKey: .layout) ?? .standard,
                      maxExpand: c.decodeIfPresent(Int.self, forKey: .maxExpand) ?? 1_000,
                      globalGroup: c.decodeIfPresent(Bool.self, forKey: .globalGroup) ?? false)
    }
    /// Requests with the default options encode as before.
    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(sources, forKey: .sources); try c.encode(registry, forKey: .registry)
        try c.encode(mode, forKey: .mode); try c.encode(budgets, forKey: .budgets)
        if !macros.isEmpty { try c.encode(macros, forKey: .macros) }
        if trust != .none { try c.encode(trust, forKey: .trust) }
        if errorColor != "#cc0000" { try c.encode(errorColor, forKey: .errorColor) }
        if layout != .standard { try c.encode(layout, forKey: .layout) }
        if maxExpand != 1_000 { try c.encode(maxExpand, forKey: .maxExpand) }
        if globalGroup { try c.encode(globalGroup, forKey: .globalGroup) }
    }
}

package enum CompileOutcome: Codable, Hashable, Sendable {
    case notRun
    case compiled(ValidatedNotationDocument)
    case rejected([Diagnostic])
}
