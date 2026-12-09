import CoreGraphics
@_exported import SwiftMathModel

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

    package init(metrics: FormulaMetrics, scale: Double = 1, padding: Double = 0) throws {
        guard scale.isFinite, scale > 0, padding.isFinite, padding >= 0 else {
            throw ContractError.invalid("Invalid drawing scale or padding")
        }
        let ink = metrics.inkBounds
        let minX = min(0, ink.origin.x.value)
        let maxX = max(metrics.advance.value, ink.origin.x.value + ink.width.value)
        let minY = min(-metrics.descent.value, ink.origin.y.value)
        let maxY = max(metrics.ascent.value, ink.origin.y.value + ink.height.value)
        let width = (maxX - minX) * scale + 2 * padding
        let height = (maxY - minY) * scale + 2 * padding
        let x = padding - minX * scale
        let y = padding + maxY * scale
        guard [minX, maxX, minY, maxY, width, height, x, y, metrics.advance.value * scale,
               metrics.ascent.value * scale, metrics.descent.value * scale, metrics.mathAxis.value * scale]
            .allSatisfy(\.isFinite) else {
            throw ContractError.invalid("Drawing viewport overflow")
        }
        self.metrics = metrics; self.scale = scale; self.padding = padding
        mathBounds = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        size = CGSize(width: width, height: height)
        baseline = CGPoint(x: x, y: y)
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
