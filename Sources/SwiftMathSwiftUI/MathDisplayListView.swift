import SwiftUI
import CoreGraphics
@_exported import SwiftMathQuartz
@_exported import SwiftMathNative

/// Shows a formula that was already drawn as PDF, as vector graphics.
///
/// Draw the artifact first, for example as ``HeadlessResult/nativePDF``, then
/// show it with this view. ``MathView`` does both steps for you.
public struct MathDisplayListView: View {
    /// The drawn formula.
    public let artifact: QuartzPDFArtifact
    /// What VoiceOver reads for the formula.
    public let accessibilityDescription: String

    /// Draws in the environment's primary colour; false keeps the colours the formula sets itself.
    let tintsWithPrimary: Bool

    /// A view that draws the artifact in the environment's primary colour.
    public init(artifact: QuartzPDFArtifact, accessibilityDescription: String) {
        self.init(artifact: artifact, accessibilityDescription: accessibilityDescription, tintsWithPrimary: true)
    }
    /// A view that draws the artifact, tinted or in its own colours.
    ///
    /// - Parameter tintsWithPrimary: true draws in the environment's primary colour,
    ///   for a formula drawn in black; false keeps the colours of the artifact, for a
    ///   formula that sets its own colours (draw one artifact per appearance then).
    public init(artifact: QuartzPDFArtifact, accessibilityDescription: String, tintsWithPrimary: Bool) {
        self.artifact = artifact
        self.accessibilityDescription = accessibilityDescription
        self.tintsWithPrimary = tintsWithPrimary
    }

    /// The formula, sized to its frame.
    public var body: some View {
        let data = artifact.data
        let viewport = artifact.viewport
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
        .accessibilityLabel(Text(accessibilityDescription))
    }
}
