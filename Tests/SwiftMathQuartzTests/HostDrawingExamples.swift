import CoreGraphics
import SwiftMathModel
import SwiftMathNativeContracts
import SwiftMathQuartz

/// Compiled D02.host-guide.v1 examples; these functions schedule no work or cleanup.
enum D02HostDrawingExamples {
    /// Synchronous: call on the exact NativeFontAccess owner's admitted context.
    /// A LayoutResult parameter does not assert that a production C result exists.
    static func pdfForLayout(_ layout: LayoutResult, owner: any NativeFontAccess,
                             scale: Double = 1, padding: Double = 0) throws -> RenderedFormula {
        try QuartzRenderer.pdf(layout.displayList, fonts: owner, scale: scale, padding: padding)
    }

    /// On error, discard the destination. State restoration cannot undo emitted marks.
    static func drawLayout(_ layout: LayoutResult, owner: any NativeFontAccess,
                           in context: CGContext, coordinates: RenderedFormula.Coordinates,
                           foreground: CGColor, scale: Double = 1,
                           padding: Double = 0) throws -> QuartzDrawReceipt {
        let viewport = try RenderedFormula.Viewport(metrics: layout.displayList.metrics, scale: scale, padding: padding)
        return try QuartzRenderer.draw(layout.displayList, in: context, fonts: owner,
            viewport: viewport, coordinates: coordinates, foreground: foreground)
    }

    /// The caller supplies the source profile/spans from this exact result's source.
    static func diagnostic(_ failure: QuartzDrawingError, source: SourceDocument,
                           spans: [SourceSpan] = []) -> Diagnostic {
        failure.diagnostic(sourceProfile: source.profile, spans: spans)
    }
}
