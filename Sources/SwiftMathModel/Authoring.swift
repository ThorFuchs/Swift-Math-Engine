import Foundation

/// Closed semantic spaces. Source selection is separate from typed vocabulary.
package enum ExplicitSpaceIntent: String, Codable, Hashable, Sendable, CaseIterable {
    case thinMu, mediumMu, thickMu, halfEm, em, doubleEm
    case negativeThinMu, negativeMediumMu, negativeThickMu
    package enum Unit: String, Codable, Hashable, Sendable { case mu, em }
    package var unit: Unit { [.halfEm, .em, .doubleEm].contains(self) ? .em : .mu }
    package var value: Double {
        switch self {
        case .thinMu: 3; case .mediumMu: 4; case .thickMu: 5
        case .halfEm: 0.5; case .em: 1; case .doubleEm: 2
        case .negativeThinMu: -3; case .negativeMediumMu: -4; case .negativeThickMu: -5
        }
    }
    package var isNegative: Bool { value < 0 }
}
package enum AuthoringTier: String, Codable, Hashable, Sendable { case primary, stretch }
package enum TableLengthUnit: String, Codable, Hashable, Sendable { case pt, em, ex }
/// Logical TeX length, not measured drawing coordinates. Layout owns conversion.
package struct TableLength: Codable, Hashable, Sendable {
    package let value: Double
    package let unit: TableLengthUnit
    package init(value: Double, unit: TableLengthUnit) { self.value = value; self.unit = unit }
}
package struct TableRowDistance: Codable, Hashable, Sendable {
    package let row: Int
    package let length: TableLength
    package let origin: NotationOrigin
    package init(row: Int, length: TableLength, origin: NotationOrigin) {
        self.row = row; self.length = length; self.origin = origin
    }
}
package enum TableRuleStyle: String, Codable, Hashable, Sendable { case solid, dashed }
package struct TableRule: Codable, Hashable, Sendable {
    package let boundary: Int
    package let style: TableRuleStyle
    package let origin: NotationOrigin
    package init(boundary: Int, style: TableRuleStyle, origin: NotationOrigin) {
        self.boundary = boundary; self.style = style; self.origin = origin
    }
}
package struct TableAuthoringIntent: Codable, Hashable, Sendable {
    package let rowDistances: [TableRowDistance]
    package let horizontalRules: [TableRule]
    package let verticalRules: [TableRule]
    package init(rowDistances: [TableRowDistance] = [], horizontalRules: [TableRule] = [], verticalRules: [TableRule] = []) {
        self.rowDistances = rowDistances; self.horizontalRules = horizontalRules; self.verticalRules = verticalRules
    }
    package var isEmpty: Bool { rowDistances.isEmpty && horizontalRules.isEmpty && verticalRules.isEmpty }
}
/// Structural schema and finite work caps. Reserved stretch intent is not activation.
package enum AuthoringContract {
    package static let revision = "W14.AUTHORING.v1"
    package static let schemaVersion = 7
    package static let maximumNumericDigits = 12
    package static let maximumFractionDigits = 6
    package static let maximumLengthMagnitude = 1_024.0
    package static let maximumRuleRecords = 4_096
    package static let maximumRulesPerBoundary = 8
    package static let maximumDashSegmentsPerRule = 4_096
    package static let maximumTableDecorationOperations = 16_384
    package static let maximumRequestDecorationOperations = 65_536
    package static let spaceRecipeID = "W14.authoring.space.v1"
    package static let substackRecipeID = "W14.authoring.substack.v1"
    package static let minimumRuleThickness = 0.0

    package static let positiveSpaceInputs = ["\\,", "\\thinspace", "\\:", "\\>", "\\medspace", "\\;", "\\thickspace", "\\enspace", "\\enskip", "\\quad", "\\qquad"]
    package static let negativeSpaceInputs = ["\\!", "\\negthinspace", "\\negmedspace", "\\negthickspace"]
    package static func space(for input: String) -> ExplicitSpaceIntent? {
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
    static func validate(_ draft: NotationDraft, budgets: EngineBudgets) throws {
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
                guard abs(distance.length.value) <= maximumLengthMagnitude else { throw ContractError.limitExceeded("table distance magnitude") }
                previous = distance.row; try validateOrigin(distance.origin)
            }
            guard a.verticalRules.isEmpty || intent.isArray else { throw ContractError.invalid("Only array/darray admit vertical preamble rules") }
            try validateRules(a.horizontalRules, maximumBoundary: rows.count)
            try validateRules(a.verticalRules, maximumBoundary: intent.columnAlignments.count)
        }
    }
}
package struct AuthoringSelection: Codable, Hashable, Sendable {
    package let registry: RegistryIdentity
    package let tier: AuthoringTier
    package init(registry: RegistryIdentity, tier: AuthoringTier) { self.registry = registry; self.tier = tier }
    package var permitsNegative: Bool { tier == .stretch }
    package var permitsDashed: Bool { tier == .stretch }
    package var permitsRepeated: Bool { tier == .stretch }
    package var permitsCr: Bool { tier == .stretch }
    package func space(for input: String) -> ExplicitSpaceIntent? {
        guard let space = AuthoringContract.space(for: input), permitsNegative || !space.isNegative else { return nil }
        return space
    }
}
