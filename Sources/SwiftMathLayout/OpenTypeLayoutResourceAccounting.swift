import SwiftMathModel
import SwiftMathFontData

/// These are actual existing budget variables, not new configurable ceilings.
public struct OpenTypeWorkerBudgetSnapshot: Encodable, Sendable {
    public static let geometryWorkLimit = 1_000_000
    public let outputLimit, reservedProjectionScalars: Int
    public let remainingAdditionalOutputUnits, remainingConstructionParts: Int
    public let remainingPlannerWork, remainingGeometryWork: Int
    public let remainingTableDecorationOperations, chargedTableDecorationOperations: Int
    public let chargedAdditionalOutputUnits, chargedConstructionPartUnits: Int
    public let committedPlannerWork, chargedGeometryWork: Int

    init(outputLimit: Int, reserved: Int, output: Int, parts: Int, planner: Int, geometry: Int, tableDecorations: Int) {
        self.outputLimit = outputLimit; reservedProjectionScalars = reserved
        remainingAdditionalOutputUnits = output; remainingConstructionParts = parts
        remainingPlannerWork = planner; remainingGeometryWork = geometry
        chargedAdditionalOutputUnits = outputLimit-reserved-output
        chargedConstructionPartUnits = OpenTypeStretchLimits.maximumParts-parts
        committedPlannerWork = OpenTypeStretchLimits.maximumWork-planner
        chargedGeometryWork = Self.geometryWorkLimit-geometry
        remainingTableDecorationOperations = tableDecorations
        chargedTableDecorationOperations = AuthoringContract.maximumRequestDecorationOperations-tableDecorations
    }
}

public struct OpenTypeAutomaticDelimiterAttemptAccounting: Encodable, Sendable {
    public let nodeID, fenceID: NodeID
    public let sourceOrigin: NotationOrigin
    public let logicalScalar: UInt32
    public let style: MathStyle
    public let cramped: Bool
    public let pointSize: DrawingPoints
    public let axis: FontDesignUnits
    public let attempt: OpenTypeStretchAccounting
    public let budgetsBefore, budgetsAfter: OpenTypeWorkerBudgetSnapshot
}

/// Explicit opt-in inspection. One last automatic attempt plus whole-worker
/// scalar budgets keeps retention bounded independently of authored depth.
/// Other stretch paths contribute to whole-worker charges but are not falsely
/// counted as observed automatic-delimiter attempts.
public struct OpenTypeLayoutResourceAccounting: Encodable, Sendable {
    public static let revision = "W26.C.layout-resource-accounting.v1"
    public let producer: String
    public let coverage: String
    public let profile: LayoutProfile
    public let resource: OpenTypeMathResourceIdentity
    public let nominalSize: DrawingPoints
    public let automaticPlannerAttempts: Int
    public let lastAutomaticDelimiterAttempt: OpenTypeAutomaticDelimiterAttemptAccounting?
    public let terminalBudgets: OpenTypeWorkerBudgetSnapshot

    init(profile: LayoutProfile, resource: OpenTypeMathResourceIdentity, nominalSize: DrawingPoints,
         attempts: Int, last: OpenTypeAutomaticDelimiterAttemptAccounting?, budgets: OpenTypeWorkerBudgetSnapshot) {
        producer = Self.revision; coverage = "automatic-delimiter-attempts-and-whole-worker-budgets"
        self.profile = profile; self.resource = resource; self.nominalSize = nominalSize
        automaticPlannerAttempts = attempts; lastAutomaticDelimiterAttempt = last; terminalBudgets = budgets
    }
}
