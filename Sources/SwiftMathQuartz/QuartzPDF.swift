import Foundation
import CoreGraphics
import SwiftMathModel
import SwiftMathNativeContracts

/// A formula drawn as a one-page PDF, with its fonts embedded.
public struct QuartzPDFArtifact: Sendable {
    /// The PDF.
    public let data: Data
    package let receipt: QuartzDrawReceipt
    /// The frame of the page.
    public let viewport: FormulaViewport
}

extension QuartzRenderer {
    package static func pdf(_ list: DisplayList, fonts: any NativeFontAccess,
                           scale: Double = 1, padding: Double = 0,
                           foreground: CGColor = CGColor(gray: 0, alpha: 1)) throws -> QuartzPDFArtifact {
        let viewport = try FormulaViewport(metrics: list.metrics, scale: scale, padding: padding)
        guard viewport.size.width > 0, viewport.size.height > 0 else {
            throw ContractError.invalid("PDF requires a nonempty formula frame")
        }
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: viewport.size)
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else {
            throw QuartzDrawingError(code: .resourceExhausted, message: "Cannot create vector PDF context")
        }
        context.beginPDFPage(nil)
        do {
            let receipt = try draw(list, in: context, fonts: fonts, viewport: viewport,
                                   coordinates: .bottomLeftYUp, foreground: foreground)
            context.endPDFPage()
            context.closePDF()
            return QuartzPDFArtifact(data: data as Data, receipt: receipt, viewport: viewport)
        } catch {
            context.endPDFPage(); context.closePDF()
            throw error // Never publish partial bytes.
        }
    }
}
