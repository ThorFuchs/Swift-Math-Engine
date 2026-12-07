import SwiftUI
import CoreGraphics
import RhoeMathQuartz

/// Native vector replay of an already drawn display list, including manual fixtures.
/// Create the artifact synchronously on the font owner's context before constructing
/// the view. This view never captures or schedules a NativeFontAccess owner.
public struct MathDisplayListView: View {
    public let artifact: QuartzPDFArtifact
    public let accessibilityDescription: String

    public init(artifact: QuartzPDFArtifact, accessibilityDescription: String) {
        self.artifact = artifact
        self.accessibilityDescription = accessibilityDescription
    }

    public var body: some View {
        let data = artifact.data
        let viewport = artifact.viewport
        let hasSourcePaint = artifact.receipt.displayList.operations.contains { if case .setFillColor = $0 { true } else { false } }
        let canvas = Canvas(rendersAsynchronously: false) { graphics, _ in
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
        Group {
            if hasSourcePaint { canvas }
            else { canvas.brightness(1).colorMultiply(.primary) }
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
        .alignmentGuide(.firstTextBaseline) { _ in viewport.baseline.y }
        .alignmentGuide(.lastTextBaseline) { _ in viewport.baseline.y }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityDescription))
    }
}
