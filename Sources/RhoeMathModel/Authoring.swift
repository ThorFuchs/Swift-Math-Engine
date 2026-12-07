import Foundation

/// Closed semantic spaces. Source selection is separate from typed vocabulary.
public enum ExplicitSpaceIntent: String, Codable, Hashable, Sendable, CaseIterable {
    case thinMu, mediumMu, thickMu, halfEm, em, doubleEm
    case negativeThinMu, negativeMediumMu, negativeThickMu
    public enum Unit: String, Codable, Hashable, Sendable { case mu, em }
    public var unit: Unit { [.halfEm, .em, .doubleEm].contains(self) ? .em : .mu }
    public var value: Double {
        switch self {
        case .thinMu: 3; case .mediumMu: 4; case .thickMu: 5
        case .halfEm: 0.5; case .em: 1; case .doubleEm: 2
        case .negativeThinMu: -3; case .negativeMediumMu: -4; case .negativeThickMu: -5
        }
    }
    public var isNegative: Bool { value < 0 }
}
public enum AuthoringTier: String, Codable, Hashable, Sendable { case primary, stretch }
public enum TableLengthUnit: String, Codable, Hashable, Sendable { case pt, mm, cm, `in`, bp, pc, dd, cc, nd, nc, sp, px, em, ex, mu }
/// Logical TeX length, not measured drawing coordinates. Layout owns conversion.
public struct TableLength: Codable, Hashable, Sendable {
    public let value: Double
    public let unit: TableLengthUnit
    public init(value: Double, unit: TableLengthUnit) { self.value = value; self.unit = unit }
}
public struct TableRowDistance: Codable, Hashable, Sendable {
    public let row: Int
    public let length: TableLength
    public let origin: NotationOrigin
    public init(row: Int, length: TableLength, origin: NotationOrigin) {
        self.row = row; self.length = length; self.origin = origin
    }
}
public enum TableRuleStyle: String, Codable, Hashable, Sendable { case solid, dashed }
public struct TableRule: Codable, Hashable, Sendable {
    public let boundary: Int
    public let style: TableRuleStyle
    public let origin: NotationOrigin
    public init(boundary: Int, style: TableRuleStyle, origin: NotationOrigin) {
        self.boundary = boundary; self.style = style; self.origin = origin
    }
}
public struct TableAuthoringIntent: Codable, Hashable, Sendable {
    public let rowDistances: [TableRowDistance]
    public let horizontalRules: [TableRule]
    public let verticalRules: [TableRule]
    public init(rowDistances: [TableRowDistance] = [], horizontalRules: [TableRule] = [], verticalRules: [TableRule] = []) {
        self.rowDistances = rowDistances; self.horizontalRules = horizontalRules; self.verticalRules = verticalRules
    }
    public var isEmpty: Bool { rowDistances.isEmpty && horizontalRules.isEmpty && verticalRules.isEmpty }
}
/// Structural schema and finite work caps. Reserved stretch intent is not activation.
public enum AuthoringContract {
    public static let revision = "W14.AUTHORING.v1"
    public static let schemaVersion = 7
    public static let maximumNumericDigits = 12
    public static let maximumFractionDigits = 6
    public static let maximumLengthMagnitude = 1_024.0
    public static let maximumRuleRecords = 4_096
    public static let maximumRulesPerBoundary = 8
    public static let maximumDashSegmentsPerRule = 4_096
    public static let maximumTableDecorationOperations = 16_384
    public static let maximumRequestDecorationOperations = 65_536
    public static let spaceRecipeID = "W14.authoring.space.v1"
    public static let substackRecipeID = "W14.authoring.substack.v1"
    public static let minimumRuleThickness = 0.0

    public static let positiveSpaceInputs = ["\\,", "\\thinspace", "\\:", "\\>", "\\medspace", "\\;", "\\thickspace", "\\enspace", "\\enskip", "\\quad", "\\qquad"]
    public static let negativeSpaceInputs = ["\\!", "\\negthinspace", "\\negmedspace", "\\negthickspace"]
    public static func space(for input: String) -> ExplicitSpaceIntent? {
        switch input {
        case "\\,", "\\thinspace": .thinMu
        case "\\:", "\\>", "\\medspace": .mediumMu
        case "\\;", "\\thickspace": .thickMu
        case "\\enspace", "\\enskip": .halfEm
        case "\\quad": .em
        case "\\qquad": .doubleEm
        case "\\!", "\\negthinspace": .negativeThinMu
        case "\\negmedspace": .negativeMediumMu
        case "\\negthickspace": .negativeThickMu
        default: nil
        }
    }
    static func validate(_ draft: NotationDraft, budgets: EngineBudgets, authenticatedMacro: Bool = false) throws {
        let selected = draft.atomContractRevision == revision || draft.atomContractRevision == FeatureContract.revision
        var records = 0, rules = 0, originRecords = 0
        func validateOrigin(_ origin: NotationOrigin) throws {
            guard origin.spans.count <= budgets.tokens, origin.expansions.count <= budgets.expansionSteps,
                  origin.spans.count <= budgets.tokens - originRecords else {
                throw ContractError.limitExceeded("authoring origin records")
            }
            originRecords += origin.spans.count
            guard origin.expansions.count <= budgets.tokens - originRecords else { throw ContractError.limitExceeded("authoring expansion-origin records") }
            originRecords += origin.expansions.count
            guard origin.spans.contains(where: { $0.end > $0.start }) else {
                throw ContractError.invalid("Authored table metadata requires an actual source span")
            }
            try draft.sources.validate(origin)
        }
        func validateRules(_ list: [TableRule], maximumBoundary: Int) throws {
            guard list.count <= maximumRuleRecords, list.count <= budgets.drawOperations - rules,
                  list.count <= budgets.tokens - records else { throw ContractError.limitExceeded("table decoration records") }
            records += list.count; rules += list.count
            var previous = -1, repeated = 0
            for rule in list {
                guard rule.boundary >= 0, rule.boundary <= maximumBoundary, rule.boundary >= previous else {
                    throw ContractError.invalid("Off-grid or unordered table rule boundary")
                }
                repeated = rule.boundary == previous ? repeated + 1 : 1
                guard repeated <= maximumRulesPerBoundary else { throw ContractError.limitExceeded("table rules per boundary") }
                previous = rule.boundary
                try validateOrigin(rule.origin)
            }
        }
        for node in draft.nodes {
            if node.origin.recipeID == substackRecipeID {
                guard selected, case .table(_, let intent) = node.kind, intent.environment == .subarray,
                      intent.columnAlignments.allSatisfy({ $0 == .center }) else {
                    throw ContractError.invalid("Direct substack recipe requires a schema7 centered subarray table root")
                }
            }
            if node.spaceIntent != nil {
                guard records < budgets.tokens else { throw ContractError.limitExceeded("authoring command records") }
                records += 1; try validateOrigin(node.origin)
                guard selected, case .row(let children) = node.kind, children.isEmpty,
                      node.origin.spans.contains(where: { $0.end > $0.start }),
                      node.glueIntent == nil, node.compatibilityFace == nil, node.coreText == nil,
                      node.fontScope == nil, node.mathStyle == nil, node.atomClassOverride == nil, node.fontRecipe == nil,
                      node.operatorIntent == nil, node.delimiterIntent == nil, node.fenceIntent == nil, node.operatorNameAtom == nil else {
                    throw ContractError.invalid("Explicit authoring space requires schema7 and an unshared empty row without conflicting metadata")
                }
            }
            guard case .table(let rows, let intent) = node.kind, let a = intent.authoring else { continue }
            guard selected else { throw ContractError.invalid("Table authoring metadata requires schema7") }
            guard a.horizontalRules.count <= maximumRuleRecords,
                  a.verticalRules.count <= maximumRuleRecords - a.horizontalRules.count,
                  a.rowDistances.count <= rows.count, a.rowDistances.count <= budgets.tokens - records else {
                throw ContractError.limitExceeded("table authoring metadata")
            }
            records += a.rowDistances.count
            var previous = -1
            for distance in a.rowDistances {
                guard distance.row > previous, distance.row < rows.count else { throw ContractError.invalid("Duplicate or invalid retained distance row") }
                guard distance.length.value.isFinite else { throw ContractError.invalid("Nonfinite table distance") }
                if ![TableLengthUnit.pt, .em, .ex].contains(distance.length.unit) {
                    guard authenticatedMacro, draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV15CompilerProducer) else {
                        throw ContractError.invalid("Extended table units require the authenticated current macro selection")
                    }
                }
                guard abs(distance.length.value) <= maximumLengthMagnitude else { throw ContractError.limitExceeded("table distance magnitude") }
                previous = distance.row; try validateOrigin(distance.origin)
            }
            guard a.verticalRules.isEmpty || intent.isArray else { throw ContractError.invalid("Only array/darray admit vertical preamble rules") }
            try validateRules(a.horizontalRules, maximumBoundary: rows.count)
            try validateRules(a.verticalRules, maximumBoundary: intent.columnAlignments.count)
        }
    }
}
public struct AuthoringSelection: Codable, Hashable, Sendable {
    public let registry: RegistryIdentity
    public let tier: AuthoringTier
    public init(registry: RegistryIdentity, tier: AuthoringTier) { self.registry = registry; self.tier = tier }
    public var permitsNegative: Bool { tier == .stretch }
    public var permitsDashed: Bool { tier == .stretch }
    public var permitsRepeated: Bool { tier == .stretch }
    public var permitsCr: Bool { tier == .stretch }
    public func space(for input: String) -> ExplicitSpaceIntent? {
        guard let space = AuthoringContract.space(for: input), permitsNegative || !space.isNegative else { return nil }
        return space
    }
}
