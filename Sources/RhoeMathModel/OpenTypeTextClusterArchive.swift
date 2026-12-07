import Foundation

/// Inspectable, versioned sidecar carrying complete text-cluster ownership
/// alongside its exact layout. Decoding alone never grants live authority.
public struct OpenTypeTextClusterArchive: Codable, Hashable, Sendable {
    public struct Cluster: Codable, Hashable, Sendable {
        public let operationIndex: Int
        public let nodes: [NodeID]
        public let spans: [SourceSpan]
        package init(operationIndex: Int, nodes: [NodeID], spans: [SourceSpan]) {
            self.operationIndex = operationIndex; self.nodes = nodes; self.spans = spans
        }
    }
    public static let revision = "E26.STIX.text-cluster-sidecar.v1"
    public let revision: String
    /// Opaque inspection bytes. A decoded archive does not authenticate notation.
    public let layoutBytes: Data
    public let clusters: [Cluster]

    package init(layout: LayoutResult, clusters: [Cluster]) throws {
        self.revision = Self.revision; self.layoutBytes = try InspectionEncoding.encode(layout); self.clusters = clusters
        try validate(against: layout)
    }
    private enum CodingKeys: String, CodingKey { case revision, layoutBytes, clusters }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        revision = try c.decode(String.self, forKey: .revision)
        layoutBytes = try c.decode(Data.self, forKey: .layoutBytes)
        clusters = try c.decode([Cluster].self, forKey: .clusters)
        guard revision == Self.revision else { throw ContractError.invalid("Unsupported cluster sidecar revision") }
    }

    /// Checks structure and exact binding. Authentic replay additionally needs
    /// a live compiler/owner and rederivation via the layout's verify method.
    public func validate(against layout: LayoutResult) throws {
        guard revision == Self.revision, try InspectionEncoding.encode(layout) == layoutBytes,
              clusters.count <= layout.request.notation.budgets.drawOperations else {
            throw ContractError.invalid("Cluster sidecar layout, version or budget mismatch")
        }
        let draft = layout.request.notation.draft
        let nodes = Dictionary(uniqueKeysWithValues: draft.nodes.map { ($0.id, $0) })
        let documents = [draft.sources.primary] + draft.sources.definitions
        var indices = Set<Int>()
        var remainingNodes = layout.request.notation.budgets.drawOperations
        var remainingSpans = layout.request.notation.budgets.drawOperations
        for cluster in clusters {
            guard cluster.operationIndex >= 0, cluster.operationIndex < layout.displayList.operations.count,
                  indices.insert(cluster.operationIndex).inserted, !cluster.nodes.isEmpty, !cluster.spans.isEmpty,
                  cluster.nodes.count <= layout.request.notation.budgets.nodes,
                  cluster.spans.count <= layout.request.notation.budgets.nodes,
                  case .glyphs(let run) = layout.displayList.operations[cluster.operationIndex],
                  run.glyphs.count == 1, run.node == cluster.nodes.first else {
                throw ContractError.invalid("Cluster sidecar operation or owner mismatch")
            }
            guard cluster.nodes.count <= remainingNodes, cluster.spans.count <= remainingSpans else {
                throw ContractError.limitExceeded("Aggregate text-cluster provenance budget")
            }
            remainingNodes -= cluster.nodes.count; remainingSpans -= cluster.spans.count
            var admitted = Set<SourceSpan>()
            for id in cluster.nodes {
                guard let node = nodes[id] else { throw ContractError.invalid("Unknown cluster source owner") }
                admitted.formUnion(node.origin.spans)
                switch node.textIntent {
                case .leaf(_, let span, _): admitted.insert(span)
                case .accent(_, let command, let argument): admitted.insert(command); admitted.insert(argument)
                default: break
                }
            }
            for span in cluster.spans {
                guard admitted.contains(span), let doc = documents.first(where: { $0.key == span.source }) else {
                    throw ContractError.invalid("Cluster span is not owned by its source nodes")
                }
                try doc.validate(span)
            }
        }
        for (index, operation) in layout.displayList.operations.enumerated() {
            guard case .glyphs(let run) = operation, let id = run.node, let node = nodes[id] else { continue }
            switch node.textIntent {
            case .leaf, .generatedLeaf, .equationTagLeaf, .accent:
                guard indices.contains(index) else { throw ContractError.invalid("Missing text-cluster mapping") }
            default: break
            }
        }
    }
}
