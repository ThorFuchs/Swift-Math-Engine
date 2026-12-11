import SwiftUI
import CoreGraphics
@_exported import SwiftMathQuartz
@_exported import SwiftMathNative

/// Native vector replay of an already drawn display list, including manual fixtures.
/// Create the artifact synchronously on the font owner's context before constructing
/// the view. This view never captures or schedules a NativeFontAccess owner.
public struct MathDisplayListView: View {
    public let artifact: QuartzPDFArtifact
    public let accessibilityDescription: String

    /// Draws in the environment's primary colour; false keeps the colours the formula sets itself.
    let tintsWithPrimary: Bool

    public init(artifact: QuartzPDFArtifact, accessibilityDescription: String) {
        self.init(artifact: artifact, accessibilityDescription: accessibilityDescription, tintsWithPrimary: true)
    }
    /// - Parameter tintsWithPrimary: true draws in the environment's primary colour,
    ///   for a formula drawn in black; false keeps the colours of the artifact, for a
    ///   formula that sets its own colours (draw one artifact per appearance then).
    public init(artifact: QuartzPDFArtifact, accessibilityDescription: String, tintsWithPrimary: Bool) {
        self.artifact = artifact
        self.accessibilityDescription = accessibilityDescription
        self.tintsWithPrimary = tintsWithPrimary
    }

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
