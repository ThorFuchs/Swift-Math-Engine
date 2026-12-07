/// Shared physical output frame. The layout remains the sole source of placement
/// and metrics; renderers only translate those values into a viewport.
package struct FormulaViewportGeometry {
    package let minX: Double, minY: Double, maxX: Double, maxY: Double
    package let width: Double, height: Double, baselineX: Double, baselineY: Double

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
            .allSatisfy(\.isFinite) else { throw ContractError.invalid("Drawing viewport overflow") }
        self.minX = minX; self.minY = minY; self.maxX = maxX; self.maxY = maxY
        self.width = width; self.height = height; self.baselineX = x; self.baselineY = y
    }
}
