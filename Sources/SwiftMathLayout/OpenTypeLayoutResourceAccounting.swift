import SwiftMathModel
import SwiftMathFontData

/// These are actual existing budget variables, not new configurable ceilings.
package struct OpenTypeWorkerBudgetSnapshot: Encodable, Sendable {
    package static let geometryWorkLimit = 1_000_000
    package let outputLimit, reservedProjectionScalars: Int
    package let remainingAdditionalOutputUnits, remainingConstructionParts: Int
    package let remainingPlannerWork, remainingGeometryWork: Int
    package let remainingTableDecorationOperations, chargedTableDecorationOperations: Int
    package let chargedAdditionalOutputUnits, chargedConstructionPartUnits: Int
    package let committedPlannerWork, chargedGeometryWork: Int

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

package struct OpenTypeAutomaticDelimiterAttemptAccounting: Encodable, Sendable {
    package let nodeID, fenceID: NodeID
    package let sourceOrigin: NotationOrigin
    package let logicalScalar: UInt32
    package let style: MathStyle
    package let cramped: Bool
    package let pointSize: DrawingPoints
    package let axis: FontDesignUnits
    package let attempt: OpenTypeStretchAccounting
    package let budgetsBefore, budgetsAfter: OpenTypeWorkerBudgetSnapshot
}

/// Explicit opt-in inspection. One last automatic attempt plus whole-worker
/// scalar budgets keeps retention bounded independently of authored depth.
/// Other stretch paths contribute to whole-worker charges but are not falsely
/// counted as observed automatic-delimiter attempts.
package struct OpenTypeLayoutResourceAccounting: Encodable, Sendable {
    package static let revision = "W26.C.layout-resource-accounting.v1"
    package let producer: String
    package let coverage: String
    package let profile: LayoutProfile
    package let resource: OpenTypeMathResourceIdentity
    package let nominalSize: DrawingPoints
    package let automaticPlannerAttempts: Int
    package let lastAutomaticDelimiterAttempt: OpenTypeAutomaticDelimiterAttemptAccounting?
    package let terminalBudgets: OpenTypeWorkerBudgetSnapshot

    init(profile: LayoutProfile, resource: OpenTypeMathResourceIdentity, nominalSize: DrawingPoints,
         attempts: Int, last: OpenTypeAutomaticDelimiterAttemptAccounting?, budgets: OpenTypeWorkerBudgetSnapshot) {
        producer = Self.revision; coverage = "automatic-delimiter-attempts-and-whole-worker-budgets"
        self.profile = profile; self.resource = resource; self.nominalSize = nominalSize
        automaticPlannerAttempts = attempts; lastAutomaticDelimiterAttempt = last; terminalBudgets = budgets
    }
}
