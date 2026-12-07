import CoreGraphics
import RhoeMathModel

/// Presentation bounds only. Mathematical placement and metrics remain layout-owned.
/// Includes advance/ascent/descent and negative ink overhang without equating them.
public struct FormulaViewport: Sendable {
    public let metrics: FormulaMetrics
    public let scale: Double
    public let padding: Double
    public let mathBounds: CGRect
    public let size: CGSize
    /// Baseline origin measured from the top-left in downward-Y host points.
    public let baseline: CGPoint
    /// Unbroken inline metrics. The paint frame can be wider/taller due to ink.
    public var scaledAdvance: Double { metrics.advance.value * scale }
    public var scaledAscent: Double { metrics.ascent.value * scale }
    public var scaledDescent: Double { metrics.descent.value * scale }
    public var scaledMathAxis: Double { metrics.mathAxis.value * scale }

    public init(metrics: FormulaMetrics, scale: Double = 1, padding: Double = 0) throws {
        let frame = try FormulaViewportGeometry(metrics: metrics, scale: scale, padding: padding)
        self.metrics = metrics; self.scale = scale; self.padding = padding
        mathBounds = CGRect(x: frame.minX, y: frame.minY, width: frame.maxX - frame.minX, height: frame.maxY - frame.minY)
        size = CGSize(width: frame.width, height: frame.height)
        baseline = CGPoint(x: frame.baselineX, y: frame.baselineY)
    }

    /// Exactly one Y inversion for a downward-Y destination; PDF uses upward Y.
    /// Backing pixels are the host context's concern and never enter math geometry.
    public func transform(to coordinates: QuartzCoordinates) -> CGAffineTransform {
        switch coordinates {
        case .topLeftYDown:
            CGAffineTransform(a: scale, b: 0, c: 0, d: -scale,
                              tx: baseline.x, ty: baseline.y)
        case .bottomLeftYUp:
            CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                              tx: baseline.x, ty: size.height - baseline.y)
        }
    }
}

public enum QuartzCoordinates: Sendable { case topLeftYDown, bottomLeftYUp }
