import SwiftMathModel
import SwiftMathFontData

/// Native physical inspection only, preserving the original logical identity.
/// Both measurements are in the authenticated font's design units. The original
/// width plan is retained separately from the actual drawn substituted glyph.
package struct OpenTypePhysicalAccentSelection: Encodable, Sendable {
    package let role: OpenTypeW26AccentContract.PhysicalRole
    package let nodeID, accentOwner: NodeID
    package let sourceOrigin: NotationOrigin
    package let logicalScalar: UInt32
    package let style: MathStyle
    package let cramped: Bool
    package let original, substitute: OpenTypeGlyphMeasurement
    package let originalConstruction: OpenTypeStretchPlan?
    package let pointSize, nucleusPointSize: DrawingPoints
    package let baseInkTop: FontDesignUnits?
    package let resource: OpenTypeMathResourceIdentity
    package private(set) var origin: MathPoint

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
