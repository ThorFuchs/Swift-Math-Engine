import RhoeMathModel

/// Bounded construction of the released Model vocabulary. This does not parse source
/// or invent normalization/geometry beyond the admitted containment contract.
public struct NotationBuilder {
    public let request: CompileRequest
    public private(set) var nodes: [NotationNode] = []
    private var pending = Set<NodeID>()
    private var allocatedNodeWork = 0
    private let allowGeneratedRelation: Bool

    public init(request: CompileRequest) { self.request = request; self.allowGeneratedRelation = false }

    /// Allows construction only; the live compiler must authenticate generated
    /// tokens and the public finalizer still cannot grant macro authority.
    package init(request: CompileRequest, allowGeneratedRelation: Bool) {
        self.request = request; self.allowGeneratedRelation = allowGeneratedRelation
    }

    @discardableResult
    public mutating func append(_ kind: NotationKind, origin: NotationOrigin,
                                compatibilityFace: KaTeXAtomFace? = nil, coreText: String? = nil,
                                fontScope: MathAlphabet? = nil, mathStyle: MathStyle? = nil,
                                atomClassOverride: AtomClass? = nil, fontRecipe: FontAtomRecipe? = nil,
                                operatorIntent: OperatorIntent? = nil, delimiterIntent: DelimiterIntent? = nil,
                                fenceIntent: FenceIntent? = nil, operatorNameAtom: OperatorNameAtomIntent? = nil,
                                glueIntent: MathGlueIntent? = nil, spaceIntent: ExplicitSpaceIntent? = nil,
                                decorationIntent: DecorationIntent? = nil,
                                generalizedFractionIntent: GeneralizedFractionIntent? = nil,
                                rawDataAnnotation: RawDataAnnotation? = nil,
                                negatedRelationIntent: NegatedRelationIntent? = nil,
                                textIntent: TextNodeIntent? = nil,
                                stackedAttachmentIntent: StackedAttachmentIntent? = nil,
                                stretchArrowIntent: StretchArrowIntent? = nil,
                                presentationIntent: PresentationIntent? = nil) throws -> NodeID {
        guard allocatedNodeWork < request.budgets.nodes, UInt64(nodes.count) < UInt64(UInt32.max) else {
            throw ContractError.limitExceeded("nodes")
        }
        try request.sources.validate(origin, allowGeneratedRelation: allowGeneratedRelation)
        let id = NodeID(rawValue: UInt32(nodes.count))
        nodes.append(.init(id: id, kind: kind, origin: origin, compatibilityFace: compatibilityFace, coreText: coreText,
                           fontScope: fontScope, mathStyle: mathStyle, atomClassOverride: atomClassOverride, fontRecipe: fontRecipe,
                           operatorIntent: operatorIntent, delimiterIntent: delimiterIntent, fenceIntent: fenceIntent,
                           operatorNameAtom: operatorNameAtom, glueIntent: glueIntent, spaceIntent: spaceIntent,
                           decorationIntent: decorationIntent, generalizedFractionIntent: generalizedFractionIntent,
                           rawDataAnnotation: rawDataAnnotation, negatedRelationIntent: negatedRelationIntent,
                           textIntent: textIntent, stackedAttachmentIntent: stackedAttachmentIntent,
                           stretchArrowIntent: stretchArrowIntent, presentationIntent: presentationIntent))
        allocatedNodeWork += 1
        return id
    }

    /// Discard a successfully parsed, semantically ignored argument's temporary
    /// tree. Allocation work is NOT refunded. Retained children must never point
    /// into the discarded suffix; original source provenance is retained by the
    /// caller through the released Model argument-origin contract.
    public mutating func discardAppendedNodes(from count: Int) throws {
        guard count >= 0, count <= nodes.count,
              nodes.prefix(count).allSatisfy({ $0.kind.children.allSatisfy { Int($0.rawValue) < count } }) else {
            throw ContractError.invalid("Transient argument discard would invalidate retained ownership")
        }
        nodes.removeSubrange(count..<nodes.count)
        pending = Set(pending.filter { Int($0.rawValue) < count })
    }

    /// Reserve ownership before parsing a rooted body. Finalization rejects an
    /// unfinished reservation; replacement never changes the stable node ID.
    public mutating func reserve(origin: NotationOrigin) throws -> NodeID {
        let id = try append(.row([]), origin: origin)
        pending.insert(id)
        return id
    }

    public mutating func replace(_ node: NotationNode) throws {
        guard Int(node.id.rawValue) < nodes.count else { throw ContractError.invalid("Unknown builder node") }
        try request.sources.validate(node.origin, allowGeneratedRelation: allowGeneratedRelation)
        nodes[Int(node.id.rawValue)] = node
        pending.remove(node.id)
    }

    public func finalize(root: NodeID, compilerRevision: String,
                         atomContractRevision: String? = nil) throws -> ValidatedNotationDocument {
        try ValidatedNotationDocument(draft(root: root, compilerRevision: compilerRevision,
                                             atomContractRevision: atomContractRevision), budgets: request.budgets)
    }

    /// Package-only construction input; it has no backend authority until the
    /// selected compiler has validated and bound it to the actual request.
    package func draft(root: NodeID, compilerRevision: String,
                       atomContractRevision: String? = nil) throws -> NotationDraft {
        guard !compilerRevision.isEmpty else { throw ContractError.invalid("Missing compiler revision") }
        guard pending.isEmpty else { throw ContractError.invalid("Unfinished notation ownership reservation") }
        return .init(sources: request.sources, registry: request.registry,
            mode: request.mode, producer: .compatibilityCompiler(revision: compilerRevision),
            root: root, nodes: nodes, atomContractRevision: atomContractRevision)
    }
}
