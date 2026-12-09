import SwiftMathModel
import SwiftMathFontData

public struct OpenTypeDelimiterGlyphPlacement: Encodable, Sendable {
    public let measurement: OpenTypeGlyphMeasurement
    public let x, baseline: FontDesignUnits
}

/// Native diagnostic values; never part of logical Core or notation. DU positions
/// are local to this fence. origin locates that fence in the final point-space list.
public struct OpenTypeDelimiterSelection: Encodable, Sendable {
    public let nodeID, fenceID: NodeID
    public let sourceOrigin: NotationOrigin
    public let logicalScalar: UInt32?
    public let intent: DelimiterIntent
    public let style: MathStyle
    public let cramped: Bool
    public let pointSize: DrawingPoints
    public let axis, target, logicalBottom, advance: FontDesignUnits
    public let nullAdvance: DrawingPoints
    public let plan: OpenTypeStretchPlan?
    public let placements: [OpenTypeDelimiterGlyphPlacement]
    public private(set) var origin: MathPoint

    func translated(x: Double, y: Double) throws -> Self {
        var copy = self
        copy.origin = try .init(x: DrawingPoints(origin.x.value + x), y: DrawingPoints(origin.y.value + y))
        return copy
    }
}

public struct OpenTypeLayoutEvaluation: Encodable, Sendable {
    public let outcome: NativeOutcome
    public let delimiterSelections: [OpenTypeDelimiterSelection]
    public let constructionSelections: [OpenTypeConstructionSelection]
    public let fixedDelimiterSelections: [OpenTypeFixedDelimiterSelection]
    public let resourceAccounting: OpenTypeLayoutResourceAccounting?
    public let physicalAccentSelections: [OpenTypePhysicalAccentSelection]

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
    public func encode(to encoder: any Encoder) throws {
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
public struct OpenTypeFixedDelimiterSelection: Encodable, Sendable {
    public let nodeID: NodeID
    public let sourceOrigin: NotationOrigin
    public let logicalScalar: UInt32?
    public let intent: DelimiterIntent
    public let style: MathStyle
    public let cramped: Bool
    public let pointSize: DrawingPoints
    public let axis, target, logicalBottom, advance: FontDesignUnits
    public let plan: OpenTypeStretchPlan?
    public let placements: [OpenTypeDelimiterGlyphPlacement]
    public private(set) var origin: MathPoint

    func translated(x: Double, y: Double) throws -> Self {
        var copy = self
        copy.origin = try .init(x:DrawingPoints(origin.x.value+x),y:DrawingPoints(origin.y.value+y))
        return copy
    }
}

/// Native ledger for radicals/operators/implicit fraction signs, without inventing
/// source endpoint/fence identities. DU placements are local to the original node;
/// origin is that node's translation in the final point-space display list.
public struct OpenTypeConstructionSelection: Encodable, Sendable {
    public enum Kind: String, Encodable, Sendable {
        case radical, displayOperator
        /// The actual fraction node owns implicit delimiters; no source endpoint
        /// or enclosing fence ID is manufactured for these physical operations.
        case fractionLeftDelimiter, fractionRightDelimiter
        case horizontalDecoration
    }
    public let kind: Kind
    public let nodeID: NodeID
    public let sourceOrigin: NotationOrigin
    public let logicalScalar: UInt32
    public let style: MathStyle
    public let cramped: Bool
    public let pointSize: DrawingPoints
    public let plan: OpenTypeStretchPlan
    public let displayOperator: OpenTypeDisplayOperatorPlan?
    public let placements: [OpenTypeDelimiterGlyphPlacement]
    public private(set) var origin: MathPoint

    func translated(x: Double, y: Double) throws -> Self {
        var copy = self
        copy.origin = try .init(x:DrawingPoints(origin.x.value+x),y:DrawingPoints(origin.y.value+y))
        return copy
    }
}
