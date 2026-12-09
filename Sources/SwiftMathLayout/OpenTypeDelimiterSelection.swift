import SwiftMathModel
import SwiftMathFontData

package struct OpenTypeDelimiterGlyphPlacement: Encodable, Sendable {
    package let measurement: OpenTypeGlyphMeasurement
    package let x, baseline: FontDesignUnits
}

/// Native diagnostic values; never part of logical Core or notation. DU positions
/// are local to this fence. origin locates that fence in the final point-space list.
package struct OpenTypeDelimiterSelection: Encodable, Sendable {
    package let nodeID, fenceID: NodeID
    package let sourceOrigin: NotationOrigin
    package let logicalScalar: UInt32?
    package let intent: DelimiterIntent
    package let style: MathStyle
    package let cramped: Bool
    package let pointSize: DrawingPoints
    package let axis, target, logicalBottom, advance: FontDesignUnits
    package let nullAdvance: DrawingPoints
    package let plan: OpenTypeStretchPlan?
    package let placements: [OpenTypeDelimiterGlyphPlacement]
    package private(set) var origin: MathPoint

    func translated(x: Double, y: Double) throws -> Self {
        var copy = self
        copy.origin = try .init(x: DrawingPoints(origin.x.value + x), y: DrawingPoints(origin.y.value + y))
        return copy
    }
}

package struct OpenTypeLayoutEvaluation: Encodable, Sendable {
    package let outcome: NativeOutcome
    package let delimiterSelections: [OpenTypeDelimiterSelection]
    package let constructionSelections: [OpenTypeConstructionSelection]
    package let fixedDelimiterSelections: [OpenTypeFixedDelimiterSelection]
    package let resourceAccounting: OpenTypeLayoutResourceAccounting?
    package let physicalAccentSelections: [OpenTypePhysicalAccentSelection]

    init(outcome: NativeOutcome, delimiterSelections: [OpenTypeDelimiterSelection],
         constructionSelections: [OpenTypeConstructionSelection] = [],
         fixedDelimiterSelections: [OpenTypeFixedDelimiterSelection] = [],
         resourceAccounting: OpenTypeLayoutResourceAccounting? = nil,
         physicalAccentSelections: [OpenTypePhysicalAccentSelection] = []) {
        self.outcome = outcome; self.delimiterSelections = delimiterSelections
        self.constructionSelections = constructionSelections
        self.fixedDelimiterSelections = fixedDelimiterSelections
        self.resourceAccounting = resourceAccounting
        self.physicalAccentSelections = physicalAccentSelections
    }

    private enum CodingKeys: String, CodingKey { case outcome, delimiterSelections, constructionSelections, fixedDelimiterSelections, resourceAccounting, physicalAccentSelections }
    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy:CodingKeys.self)
        try container.encode(outcome,forKey:.outcome)
        try container.encode(delimiterSelections,forKey:.delimiterSelections)
        // Preserve the historical O1/O1v2/O2/O3 inspection wire exactly.
        if !constructionSelections.isEmpty { try container.encode(constructionSelections,forKey:.constructionSelections) }
        if !fixedDelimiterSelections.isEmpty { try container.encode(fixedDelimiterSelections,forKey:.fixedDelimiterSelections) }
        if let resourceAccounting { try container.encode(resourceAccounting,forKey:.resourceAccounting) }
        if !physicalAccentSelections.isEmpty { try container.encode(physicalAccentSelections,forKey:.physicalAccentSelections) }
    }
}

/// Original standalone fixed node, with no invented enclosing fence identity.
/// `intent` retains its source command/ordinal/class; `style` is the source style
/// while `pointSize` is the actual nominal-text render size. A ready variant's
/// placements keep native baseline zero; an assembly uses the nominal MATH axis.
/// E ACKed this additive inspection route; it is emitted only by new execution.
package struct OpenTypeFixedDelimiterSelection: Encodable, Sendable {
    package let nodeID: NodeID
    package let sourceOrigin: NotationOrigin
    package let logicalScalar: UInt32?
    package let intent: DelimiterIntent
    package let style: MathStyle
    package let cramped: Bool
    package let pointSize: DrawingPoints
    package let axis, target, logicalBottom, advance: FontDesignUnits
    package let plan: OpenTypeStretchPlan?
    package let placements: [OpenTypeDelimiterGlyphPlacement]
    package private(set) var origin: MathPoint

    func translated(x: Double, y: Double) throws -> Self {
        var copy = self
        copy.origin = try .init(x:DrawingPoints(origin.x.value+x),y:DrawingPoints(origin.y.value+y))
        return copy
    }
}

/// Native ledger for radicals/operators/implicit fraction signs, without inventing
/// source endpoint/fence identities. DU placements are local to the original node;
/// origin is that node's translation in the final point-space display list.
package struct OpenTypeConstructionSelection: Encodable, Sendable {
    package enum Kind: String, Encodable, Sendable {
        case radical, displayOperator
        /// The actual fraction node owns implicit delimiters; no source endpoint
        /// or enclosing fence ID is manufactured for these physical operations.
        case fractionLeftDelimiter, fractionRightDelimiter
        case horizontalDecoration
    }
    package let kind: Kind
    package let nodeID: NodeID
    package let sourceOrigin: NotationOrigin
    package let logicalScalar: UInt32
    package let style: MathStyle
    package let cramped: Bool
    package let pointSize: DrawingPoints
    package let plan: OpenTypeStretchPlan
    package let displayOperator: OpenTypeDisplayOperatorPlan?
    package let placements: [OpenTypeDelimiterGlyphPlacement]
    package private(set) var origin: MathPoint

    func translated(x: Double, y: Double) throws -> Self {
        var copy = self
        copy.origin = try .init(x:DrawingPoints(origin.x.value+x),y:DrawingPoints(origin.y.value+y))
        return copy
    }
}
