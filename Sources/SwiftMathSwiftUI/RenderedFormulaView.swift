import SwiftUI
import CoreGraphics
@_exported import SwiftMathQuartz
@_exported import SwiftMathNative

/// Shows a formula that was already drawn as PDF, as vector graphics.
///
/// Draw the formula first, for example as ``RenderResult/renderedFormula``, then
/// show it with this view. ``MathView`` does both steps for you.
public struct RenderedFormulaView: View {
    private let formula: RenderedFormula
    private let label: String
    private let tintsWithPrimary: Bool

    /// A view that shows a drawn formula.
    ///
    /// - Parameters:
    ///   - formula: the drawn formula.
    ///   - accessibilityLabel: what assistive technologies read for the formula.
    ///   - tintsWithPrimary: true draws in the environment's primary colour, for a
    ///     formula drawn in black; false keeps the formula's own colours, for one
    ///     that sets them (draw one formula per appearance then).
    public init(_ formula: RenderedFormula, accessibilityLabel: String, tintsWithPrimary: Bool = true) {
        self.formula = formula
        self.label = accessibilityLabel
        self.tintsWithPrimary = tintsWithPrimary
    }

    /// The formula, sized to its frame.
    public var body: some View {
        let data = formula.data
        let viewport = formula.viewport
        Canvas(rendersAsynchronously: false) { graphics, _ in
            graphics.withCGContext { context in
                guard let provider = CGDataProvider(data: data as CFData),
                      let document = CGPDFDocument(provider), let page = document.page(at: 1) else { return }
                context.saveGState()
                // The PDF is upward-Y; this is its single conversion to SwiftUI.
                context.translateBy(x: 0, y: viewport.size.height)
                context.scaleBy(x: 1, y: -1)
                context.drawPDFPage(page)
                context.restoreGState()
            }
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
        // Promote RGB to white while retaining vector alpha, then apply native
        // primary paint (including its appearance-dependent color and opacity).
        .brightness(tintsWithPrimary ? 1 : 0)
        .colorMultiply(tintsWithPrimary ? .primary : .white)
        .alignmentGuide(.firstTextBaseline) { _ in viewport.baseline.y }
        .alignmentGuide(.lastTextBaseline) { _ in viewport.baseline.y }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
    }
}
