import SwiftMathModel
import SwiftMathFontData

/// Native physical inspection only, preserving the original logical identity.
/// Both measurements are in the authenticated font's design units. The original
/// width plan is retained separately from the actual drawn substituted glyph.
public struct OpenTypePhysicalAccentSelection: Encodable, Sendable {
    public let role: OpenTypeW26AccentContract.PhysicalRole
    public let nodeID, accentOwner: NodeID
    public let sourceOrigin: NotationOrigin
    public let logicalScalar: UInt32
    public let style: MathStyle
    public let cramped: Bool
    public let original, substitute: OpenTypeGlyphMeasurement
    public let originalConstruction: OpenTypeStretchPlan?
    public let pointSize, nucleusPointSize: DrawingPoints
    public let baseInkTop: FontDesignUnits?
    public let resource: OpenTypeMathResourceIdentity
    public private(set) var origin: MathPoint

    init(role: OpenTypeW26AccentContract.PhysicalRole, nodeID: NodeID, accentOwner: NodeID,
         sourceOrigin: NotationOrigin, logicalScalar: UInt32, style: MathStyle, cramped: Bool, original: OpenTypeGlyphMeasurement,
         substitute: OpenTypeGlyphMeasurement, originalConstruction: OpenTypeStretchPlan?,
         pointSize: DrawingPoints, nucleusPointSize: DrawingPoints, baseInkTop: FontDesignUnits?,
         resource: OpenTypeMathResourceIdentity, origin: MathPoint) {
        self.role = role; self.nodeID = nodeID; self.accentOwner = accentOwner
        self.sourceOrigin = sourceOrigin; self.logicalScalar = logicalScalar
        self.style = style; self.cramped = cramped
        self.original = original; self.substitute = substitute; self.originalConstruction = originalConstruction
        self.pointSize = pointSize; self.nucleusPointSize = nucleusPointSize; self.baseInkTop = baseInkTop
        self.resource = resource; self.origin = origin
    }

    func translated(x: Double, y: Double) throws -> Self {
        var copy = self
        copy.origin = try .init(x:DrawingPoints(origin.x.value+x),y:DrawingPoints(origin.y.value+y))
        return copy
    }
}
