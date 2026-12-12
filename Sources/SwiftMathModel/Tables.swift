import Foundation

/// Closed environment vocabulary. A registry selection separately activates source spellings.
package enum TableEnvironment: String, Codable, Hashable, Sendable, CaseIterable {
    case matrix, pmatrix, bmatrix, Bmatrix, vmatrix, Vmatrix, smallmatrix
    case array, darray, cases, dcases, rcases, drcases
    case matrixStar = "matrix*", pmatrixStar = "pmatrix*", bmatrixStar = "bmatrix*"
    case BmatrixStar = "Bmatrix*", vmatrixStar = "vmatrix*", VmatrixStar = "Vmatrix*"
    case subarray, aligned, gathered, alignedat
    case alignStar = "align*", gatherStar = "gather*", alignatStar = "alignat*", equationStar = "equation*", split
    /// The numbered display environments: their starred layout plus a label per row.
    case align, gather, alignat, equation
    /// A formula with a top-level \tag: one centred cell and its label. Not
    /// an authored environment; its name cannot be spelled in \begin.
    case tagged = "@tagged"
    /// KaTeX's cd.ts commutative diagram: objects and arrows on a grid,
    /// display mode only. An extension outside the pinned manifests.
    case cd = "CD"

    package static let displayCases: [Self] = [.alignStar,.gatherStar,.alignatStar,.equationStar,.split,.align,.gather,.alignat,.equation]
    /// The starred environment whose layout a numbered one shares.
    package var unnumbered: Self {
        switch self {
        case .align: .alignStar
        case .gather: .gatherStar
        case .alignat: .alignatStar
        case .equation, .tagged: .equationStar
        default: self
        }
    }
    package var isDisplayEnvironment: Bool { Self.displayCases.contains(self) }

    package static let primary: [Self] = [.matrix, .pmatrix, .bmatrix, .Bmatrix, .vmatrix, .Vmatrix,
        .smallmatrix, .array, .darray, .cases, .dcases, .rcases, .drcases]
    package var isCases: Bool { [.cases, .dcases, .rcases, .drcases].contains(self) }
    package var isArray: Bool { self == .array || self == .darray }
    package var isAlignment: Bool { [.aligned,.alignedat,.alignStar,.alignatStar,.split].contains(unnumbered) }
    package var isSmall: Bool { self == .smallmatrix || self == .subarray }
    /// Whether KaTeX's parseArray reads \arraystretch for this environment:
    /// the cases family, smallmatrix and subarray pass their own, and CD
    /// builds its array itself; a top-level \tag is no array.
    package var readsArrayStretch: Bool { !isCases && !isSmall && self != .cd && self != .tagged }
    package var isStarred: Bool { [.matrixStar,.pmatrixStar,.bmatrixStar,.BmatrixStar,.vmatrixStar,.VmatrixStar].contains(self) }
    package var cellStyle: MathStyle {
        switch unnumbered {
        case .smallmatrix, .subarray: .script
        case .darray, .dcases, .drcases, .aligned, .alignedat, .gathered, .alignStar, .gatherStar, .alignatStar, .equationStar, .split, .cd: .display
        default: .text
        }
    }
}

package enum TableColumnAlignment: String, Codable, Hashable, Sendable { case left, center, right }

/// Logical configuration only. Measured widths, row struts and coordinates belong to layout.
package struct TableIntent: Codable, Hashable, Sendable {
    package let environment: TableEnvironment
    package let columnAlignments: [TableColumnAlignment]
    package let alignmentPairs: Int?
    package let authoring: TableAuthoringIntent?
    package let displayProvenance: DisplayEnvironmentProvenance?
    /// Whether each row ends with one more cell, its equation label (an empty
    /// row when the row has none), after the columns.
    package let labeled: Bool?
    /// KaTeX's \arraystretch, when the formula defines it and the environment
    /// reads it (every one but the cases family, smallmatrix, subarray and CD).
    package let arrayStretch: Double?
    package init(environment: TableEnvironment, columnAlignments: [TableColumnAlignment], alignmentPairs: Int? = nil, authoring: TableAuthoringIntent? = nil, displayProvenance: DisplayEnvironmentProvenance? = nil, labeled: Bool = false, arrayStretch: Double? = nil) {
        self.environment = environment; self.columnAlignments = columnAlignments; self.alignmentPairs = alignmentPairs; self.authoring = authoring; self.displayProvenance = displayProvenance
        self.labeled = labeled ? true : nil
        self.arrayStretch = environment.readsArrayStretch ? arrayStretch : nil
    }
    /// The row strut scale: KaTeX's arraystretch (src/environments/array.ts).
    package var stretch: Double { arrayStretch ?? (isCases ? 1.2 : isSmall ? 0.5 : 1) }
    package var hasLabels: Bool { labeled == true }
    /// The rows without their label cells.
    package func body(_ rows: [[NodeID]]) -> [[NodeID]] { hasLabels ? rows.map { Array($0.dropLast()) } : rows }
    /// Each row's label cell, when the table has labels.
    package func labels(_ rows: [[NodeID]]) -> [NodeID]? { hasLabels ? rows.compactMap(\.last) : nil }
    package var cellStyle: MathStyle { environment.cellStyle }
    package var resetsCellFont: Bool { true }
    package var isCases: Bool { environment.isCases }
    package var isArray: Bool { environment.isArray }
    package var isAlignment: Bool { environment.isAlignment }
    package var isSmall: Bool { environment.isSmall }
}

package enum TableContract {
    package static let revision = "W13.TABLE.v1"
    package static let schemaVersion = 6
    package static let maximumRows = 1_024
    package static let maximumColumns = 256
    package static let maximumCells = 16_384
    package static let paddingRecipeID = "W13.table.padding.v1"
    package static let fenceRecipeID = "W13.table.fence.v1"
    package static let alignmentPrefixRecipeID = "W13.table.alignment-prefix.v1"

    /// Run before flattening children or multiplying caller-controlled dimensions.
    package static func validate(rows: [[NodeID]], intent: TableIntent, budgets: EngineBudgets) throws {
        let r = rows.count, c = intent.columnAlignments.count
        guard r <= maximumRows, c <= maximumColumns else { throw ContractError.limitExceeded("table dimensions") }
        if r == 0 {
            guard c == 0 else { throw ContractError.invalid("Empty table has no effective columns") }
        } else {
            guard c > 0 else { throw ContractError.invalid("Nonempty table has no columns") }
            guard r <= min(maximumCells, budgets.nodes) / c else { throw ContractError.limitExceeded("table cells") }
            guard rows.allSatisfy({ $0.count == c + (intent.hasLabels ? 1 : 0) }) else { throw ContractError.invalid("Table rows must be rectangular") }
        }
        let e = intent.environment.unnumbered
        if e == .equationStar {
            guard r <= 1, c <= 1, intent.columnAlignments.allSatisfy({ $0 == .center }) else { throw ContractError.invalid("Equation requires one row/column") }
        } else if e == .gatherStar {
            guard intent.columnAlignments.allSatisfy({ $0 == .center }) else { throw ContractError.invalid("Gather columns must be centered") }
        } else if e.isCases {
            guard c <= 2, intent.columnAlignments.allSatisfy({ $0 == .left }) else {
                throw ContractError.invalid("Cases require at most two left-aligned columns")
            }
        } else if e == .subarray {
            guard c <= 1, !intent.columnAlignments.contains(.right) else { throw ContractError.invalid("Subarray requires one l/c column") }
        } else if e == .gathered {
            guard c <= 1, intent.columnAlignments.allSatisfy({ $0 == .center }) else { throw ContractError.invalid("Gathered requires one centered column") }
        } else if e.isAlignment {
            for (i, a) in intent.columnAlignments.enumerated() {
                guard a == (i.isMultiple(of: 2) ? .right : .left) else { throw ContractError.invalid("Alignment anchors must alternate right/left") }
            }
        } else if e.isStarred {
            guard Set(intent.columnAlignments).count <= 1 else { throw ContractError.invalid("Starred matrix alignment must be uniform") }
        } else if !e.isArray {
            // CD's columns are centered too.
            guard intent.columnAlignments.allSatisfy({ $0 == .center }) else { throw ContractError.invalid("Matrix columns must be centered") }
        }
        if e == .split, c > 2 { throw ContractError.invalid("Split requires at most two columns") }
        if e == .alignedat || e == .alignatStar {
            guard let pairs = intent.alignmentPairs, pairs > 0, pairs <= maximumColumns / 2, c <= pairs * 2 else {
                throw ContractError.invalid("Alignedat pair count/width mismatch")
            }
        } else if intent.alignmentPairs != nil { throw ContractError.invalid("Only alignedat has an explicit pair count") }
    }

    static func validate(_ draft: NotationDraft, budgets: EngineBudgets) throws {
        let byID = Dictionary(uniqueKeysWithValues: draft.nodes.map { ($0.id, $0) })
        var displaySpanWork = 0, displayExpansionWork = 0
        for node in draft.nodes {
            guard case .table(let rows, let intent) = node.kind else { continue }
            try validate(rows: rows, intent: intent, budgets: budgets)
            try validateDisplay(intent, node: node, draft: draft, budgets: budgets, spanWork: &displaySpanWork, expansionWork: &displayExpansionWork)
            guard node.fontScope == nil, node.fontRecipe == nil, node.operatorIntent == nil,
                  node.delimiterIntent == nil, node.fenceIntent == nil, node.operatorNameAtom == nil,
                  node.glueIntent == nil, node.spaceIntent == nil, node.atomClassOverride == nil else {
                throw ContractError.invalid("Table has conflicting atom/scope metadata")
            }
            for row in rows { for child in row {
                guard let cell = byID[child] else { throw ContractError.invalid("Missing table cell") }
                if cell.origin.recipeID == paddingRecipeID {
                    guard case .row(let ids) = cell.kind, ids.isEmpty,
                          cell.origin.expansions.isEmpty,
                          cell.origin.spans.allSatisfy({ $0.start == $0.end }) else {
                        throw ContractError.invalid("Generated table padding must be an empty unshared root with zero-width provenance")
                    }
                }
            } }
        }
    }
}

/// Finite source activation passed without a Catalog dependency; not native admission.
package struct TableSelection: Codable, Hashable, Sendable {
    package let registry: RegistryIdentity
    package let environments: [TableEnvironment]
    package init(registry: RegistryIdentity, environments: [TableEnvironment]) throws {
        guard !environments.isEmpty, Set(environments).count == environments.count else {
            throw ContractError.invalid("Empty or duplicate table selection")
        }
        self.registry = registry; self.environments = environments
    }
    private enum CodingKeys: CodingKey { case registry, environments }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(registry: c.decode(RegistryIdentity.self, forKey: .registry),
            environments: c.decode([TableEnvironment].self, forKey: .environments))
    }
}
