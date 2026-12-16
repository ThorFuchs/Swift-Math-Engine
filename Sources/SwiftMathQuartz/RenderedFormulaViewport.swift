import CoreGraphics
@_exported import SwiftMathModel

extension RenderedFormula {
    /// The frame a formula is drawn in: its metrics, ink and padding, scaled.
    ///
    /// The frame covers the advance, ascent and descent and any ink that reaches
    /// beyond them, plus the padding on every side.
    public struct Viewport: Sendable {
        /// The formula's metrics in points, unscaled.
        public let metrics: FormulaMetrics
        /// The factor from points to the frame's units.
        public let scale: Double
        /// The space around the formula, in the frame's units.
        public let padding: Double
        /// The formula's box inside the frame, without the padding.
        public let mathBounds: CGRect
        /// The size of the frame, including the padding.
        public let size: CGSize
        /// The start of the formula's baseline, from the top-left corner of
        /// the frame with y pointing down.
        public let baseline: CGPoint
        /// The advance, scaled. The frame can be wider because of ink.
        public var scaledAdvance: Double { metrics.advance.value * scale }
        /// The ascent, scaled.
        public var scaledAscent: Double { metrics.ascent.value * scale }
        /// The descent, scaled.
        public var scaledDescent: Double { metrics.descent.value * scale }
        /// The height of the math axis above the baseline, scaled.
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

        /// The transform from the formula's coordinates (points from the start
        /// of the baseline, y pointing up) to the frame's, scaled.
        ///
        /// - Parameter coordinates: The coordinate system of the context the
        ///   formula is drawn into.
        /// - Returns: The transform that maps the formula's coordinates to the
        ///   frame's in that coordinate system.
        public func transform(to coordinates: Coordinates) -> CGAffineTransform {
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

    /// The coordinate system of a drawing context.
    public enum Coordinates: Sendable {
        /// Origin at the top left, y pointing down, as in UIKit and SwiftUI.
        case topLeftYDown
        /// Origin at the bottom left, y pointing up, as in Core Graphics and PDF.
        case bottomLeftYUp
    }
}
