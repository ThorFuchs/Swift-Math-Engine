import Foundation

/// Closed environment vocabulary. A registry selection separately activates source spellings.
public enum TableEnvironment: String, Codable, Hashable, Sendable, CaseIterable {
    case matrix, pmatrix, bmatrix, Bmatrix, vmatrix, Vmatrix, smallmatrix
    case array, darray, cases, dcases, rcases, drcases
    case matrixStar = "matrix*", pmatrixStar = "pmatrix*", bmatrixStar = "bmatrix*"
    case BmatrixStar = "Bmatrix*", vmatrixStar = "vmatrix*", VmatrixStar = "Vmatrix*"
    case subarray, aligned, gathered, alignedat
    case alignStar = "align*", gatherStar = "gather*", alignatStar = "alignat*", equationStar = "equation*", split

    /// Frozen W13 vocabulary in original order; old-profile controls remain23.
    public static let legacyCases: [Self] = [.matrix,.pmatrix,.bmatrix,.Bmatrix,.vmatrix,.Vmatrix,.smallmatrix,
        .array,.darray,.cases,.dcases,.rcases,.drcases,.matrixStar,.pmatrixStar,.bmatrixStar,
        .BmatrixStar,.vmatrixStar,.VmatrixStar,.subarray,.aligned,.gathered,.alignedat]
    public static let displayCases: [Self] = [.alignStar,.gatherStar,.alignatStar,.equationStar,.split]
    public var isDisplayEnvironment: Bool { Self.displayCases.contains(self) }

    public static let primary: [Self] = [.matrix, .pmatrix, .bmatrix, .Bmatrix, .vmatrix, .Vmatrix,
        .smallmatrix, .array, .darray, .cases, .dcases, .rcases, .drcases]
    public var isCases: Bool { [.cases, .dcases, .rcases, .drcases].contains(self) }
    public var isArray: Bool { self == .array || self == .darray }
    public var isAlignment: Bool { [.aligned,.alignedat,.alignStar,.alignatStar,.split].contains(self) }
    public var isSmall: Bool { self == .smallmatrix || self == .subarray }
    public var isStarred: Bool { [.matrixStar,.pmatrixStar,.bmatrixStar,.BmatrixStar,.vmatrixStar,.VmatrixStar].contains(self) }
    public var cellStyle: MathStyle {
        switch self {
        case .smallmatrix, .subarray: .script
        case .darray, .dcases, .drcases, .aligned, .alignedat, .gathered, .alignStar, .gatherStar, .alignatStar, .equationStar, .split: .display
        default: .text
        }
    }
}

public enum TableColumnAlignment: String, Codable, Hashable, Sendable { case left, center, right }

/// A label belongs to one display row; its body is part of the notation tree.
public struct TableRowTag: Codable, Hashable, Sendable {
    public enum Kind: Codable, Hashable, Sendable {
        case automatic(Int)
        case explicit(commandID: UInt32, starID: UInt32?)
    }
    public let row: Int
    public let label: NodeID
    public let kind: Kind
    public let generatedAtoms: [NodeID]
    public let origin: NotationOrigin
    package init(row: Int, label: NodeID, kind: Kind, generatedAtoms: [NodeID], origin: NotationOrigin) {
        self.row = row; self.label = label; self.kind = kind; self.generatedAtoms = generatedAtoms; self.origin = origin
    }
}

/// Actual row suppression controls, including macro contributors.
public struct TableRowSuppression: Codable, Hashable, Sendable {
    public let row: Int
    public let tokenIDs: [UInt32]
    public let origin: NotationOrigin
    /// The reference discards an otherwise empty suppressed trailing row.
    public let discardedTrailing: Bool?
    package init(row: Int, tokenIDs: [UInt32], origin: NotationOrigin, discardedTrailing: Bool? = nil) {
        self.row = row; self.tokenIDs = tokenIDs; self.origin = origin; self.discardedTrailing = discardedTrailing
    }
}

/// Logical configuration only. Measured widths, row struts and coordinates belong to layout.
public struct TableStretch: Codable, Hashable, Sendable {
    public let value: Double
    public let origin: NotationOrigin
    package init(value: Double, origin: NotationOrigin) { self.value = value; self.origin = origin }
}

public struct TableIntent: Codable, Hashable, Sendable {
    public let environment: TableEnvironment
    public let columnAlignments: [TableColumnAlignment]
    public let alignmentPairs: Int?
    public let authoring: TableAuthoringIntent?
    public let displayProvenance: DisplayEnvironmentProvenance?
    public let ignoredDisplayBreaks: [IgnoredDisplayBreak]
    public let authoredEnvironmentName: String?
    public let rowTags: [TableRowTag]
    public let rowSuppressions: [TableRowSuppression]
    public let standaloneTag: Bool?
    public let tagsOnLeft: Bool?
    public let stretch: TableStretch?
    public init(environment: TableEnvironment, columnAlignments: [TableColumnAlignment], alignmentPairs: Int? = nil, authoring: TableAuthoringIntent? = nil, displayProvenance: DisplayEnvironmentProvenance? = nil, ignoredDisplayBreaks: [IgnoredDisplayBreak] = [], authoredEnvironmentName: String? = nil, rowTags: [TableRowTag] = [], rowSuppressions: [TableRowSuppression] = [], standaloneTag: Bool? = nil, tagsOnLeft: Bool? = nil, stretch: TableStretch? = nil) {
        self.environment = environment; self.columnAlignments = columnAlignments; self.alignmentPairs = alignmentPairs; self.authoring = authoring; self.displayProvenance = displayProvenance; self.ignoredDisplayBreaks = ignoredDisplayBreaks; self.authoredEnvironmentName = authoredEnvironmentName; self.rowTags = rowTags; self.rowSuppressions = rowSuppressions; self.standaloneTag = standaloneTag; self.tagsOnLeft = tagsOnLeft; self.stretch = stretch
    }
    private enum CodingKeys: String, CodingKey { case environment, columnAlignments, alignmentPairs, authoring, displayProvenance, ignoredDisplayBreaks, authoredEnvironmentName, rowTags, rowSuppressions, standaloneTag, tagsOnLeft, stretch }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(environment:try c.decode(TableEnvironment.self,forKey:.environment),
            columnAlignments:try c.decode([TableColumnAlignment].self,forKey:.columnAlignments),
            alignmentPairs:try c.decodeIfPresent(Int.self,forKey:.alignmentPairs),
            authoring:try c.decodeIfPresent(TableAuthoringIntent.self,forKey:.authoring),
            displayProvenance:try c.decodeIfPresent(DisplayEnvironmentProvenance.self,forKey:.displayProvenance),
            ignoredDisplayBreaks:try c.decodeIfPresent([IgnoredDisplayBreak].self,forKey:.ignoredDisplayBreaks) ?? [],
            authoredEnvironmentName:try c.decodeIfPresent(String.self,forKey:.authoredEnvironmentName),
            rowTags:try c.decodeIfPresent([TableRowTag].self,forKey:.rowTags) ?? [],
            rowSuppressions:try c.decodeIfPresent([TableRowSuppression].self,forKey:.rowSuppressions) ?? [],
            standaloneTag:try c.decodeIfPresent(Bool.self,forKey:.standaloneTag),
            tagsOnLeft:try c.decodeIfPresent(Bool.self,forKey:.tagsOnLeft),
            stretch:try c.decodeIfPresent(TableStretch.self,forKey:.stretch))
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy:CodingKeys.self)
        try c.encode(environment,forKey:.environment);try c.encode(columnAlignments,forKey:.columnAlignments)
        try c.encodeIfPresent(alignmentPairs,forKey:.alignmentPairs);try c.encodeIfPresent(authoring,forKey:.authoring)
        try c.encodeIfPresent(displayProvenance,forKey:.displayProvenance)
        if !ignoredDisplayBreaks.isEmpty { try c.encode(ignoredDisplayBreaks,forKey:.ignoredDisplayBreaks) }
        try c.encodeIfPresent(authoredEnvironmentName,forKey:.authoredEnvironmentName)
        if !rowTags.isEmpty { try c.encode(rowTags,forKey:.rowTags) }
        if !rowSuppressions.isEmpty { try c.encode(rowSuppressions,forKey:.rowSuppressions) }
        try c.encodeIfPresent(standaloneTag,forKey:.standaloneTag)
        try c.encodeIfPresent(tagsOnLeft,forKey:.tagsOnLeft)
        try c.encodeIfPresent(stretch,forKey:.stretch)
    }
    public var cellStyle: MathStyle { environment.cellStyle }
    public var resetsCellFont: Bool { true }
    public var isCases: Bool { environment.isCases }
    public var isArray: Bool { environment.isArray }
    public var isAlignment: Bool { environment.isAlignment }
    public var isSmall: Bool { environment.isSmall }
}

public enum TableContract {
    public static let revision = "W13.TABLE.v1"
    public static let schemaVersion = 6
    public static let maximumRows = 1_024
    public static let maximumColumns = 256
    public static let maximumCells = 16_384
    public static let paddingRecipeID = "W13.table.padding.v1"
    public static let fenceRecipeID = "W13.table.fence.v1"
    public static let alignmentPrefixRecipeID = "W13.table.alignment-prefix.v1"

    /// Run before flattening children or multiplying caller-controlled dimensions.
    public static func validate(rows: [[NodeID]], intent: TableIntent, budgets: EngineBudgets) throws {
        let r = rows.count, c = intent.columnAlignments.count
        guard r <= maximumRows, c <= maximumColumns else { throw ContractError.limitExceeded("table dimensions") }
        if r == 0 {
            guard c == 0 else { throw ContractError.invalid("Empty table has no effective columns") }
        } else {
            guard c > 0 else { throw ContractError.invalid("Nonempty table has no columns") }
            guard r <= min(maximumCells, budgets.nodes) / c else { throw ContractError.limitExceeded("table cells") }
            guard rows.allSatisfy({ $0.count == c }) else { throw ContractError.invalid("Table rows must be rectangular") }
        }
        let e = intent.environment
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
            guard intent.columnAlignments.allSatisfy({ $0 == .center }) else { throw ContractError.invalid("Matrix columns must be centered") }
        }
        if e == .split, c > 2 { throw ContractError.invalid("Split requires at most two columns") }
        if e == .alignedat || e == .alignatStar {
            guard let pairs = intent.alignmentPairs, pairs > 0, pairs <= maximumColumns / 2, c <= pairs * 2 else {
                throw ContractError.invalid("Alignedat pair count/width mismatch")
            }
        } else if intent.alignmentPairs != nil { throw ContractError.invalid("Only alignedat has an explicit pair count") }
    }

    static func validate(_ draft: NotationDraft, budgets: EngineBudgets, authenticatedMacro: Bool = false) throws {
        let byID = Dictionary(uniqueKeysWithValues: draft.nodes.map { ($0.id, $0) })
        var displaySpanWork = 0, displayExpansionWork = 0
        for node in draft.nodes {
            guard case .table(let rows, let intent) = node.kind else { continue }
            try validate(rows: rows, intent: intent, budgets: budgets)
            try validateDisplay(intent, node: node, draft: draft, budgets: budgets, authenticatedMacro: authenticatedMacro, spanWork: &displaySpanWork, expansionWork: &displayExpansionWork)
            if let stretch = intent.stretch {
                guard authenticatedMacro, draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV15CompilerProducer),
                      !intent.isCases, !intent.isSmall, stretch.value.isFinite, stretch.value > 0,
                      stretch.value <= AuthoringContract.maximumLengthMagnitude, !stretch.origin.spans.isEmpty else {
                    throw ContractError.invalid("Custom table stretch requires its authenticated current source")
                }
                try draft.sources.validate(stretch.origin)
            }
            if intent.authoredEnvironmentName != nil || !intent.rowTags.isEmpty || !intent.rowSuppressions.isEmpty || intent.standaloneTag != nil || intent.tagsOnLeft != nil {
                guard authenticatedMacro, intent.environment.isDisplayEnvironment, (intent.displayProvenance?.macroBound == true || intent.standaloneTag == true),
                      (intent.tagsOnLeft == nil || (intent.tagsOnLeft == true && !intent.rowTags.isEmpty)),
                      intent.rowTags.count <= rows.count, Set(intent.rowTags.map(\.row)).count == intent.rowTags.count,
                      intent.rowTags.allSatisfy({ $0.row >= 0 && $0.row < rows.count && byID[$0.label] != nil }) else {
                    throw ContractError.invalid("Display labels require actual authenticated row owners")
                }
                for tag in intent.rowTags { try draft.sources.validate(tag.origin) }
                guard Set(intent.rowSuppressions.map(\.row)).count == intent.rowSuppressions.count else { throw ContractError.invalid("Duplicate row suppression") }
                for control in intent.rowSuppressions {
                    guard control.row >= 0, !control.tokenIDs.isEmpty,
                          (control.discardedTrailing == nil && control.row < rows.count
                            || control.discardedTrailing == true && control.row == rows.count && !rows.isEmpty) else {
                        throw ContractError.invalid("Invalid row suppression")
                    }
                    try draft.sources.validate(control.origin)
                }
            }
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
public struct TableSelection: Codable, Hashable, Sendable {
    public let registry: RegistryIdentity
    public let environments: [TableEnvironment]
    public init(registry: RegistryIdentity, environments: [TableEnvironment]) throws {
        guard !environments.isEmpty, Set(environments).count == environments.count else {
            throw ContractError.invalid("Empty or duplicate table selection")
        }
        self.registry = registry; self.environments = environments
    }
    private enum CodingKeys: CodingKey { case registry, environments }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(registry: c.decode(RegistryIdentity.self, forKey: .registry),
            environments: c.decode([TableEnvironment].self, forKey: .environments))
    }
}
