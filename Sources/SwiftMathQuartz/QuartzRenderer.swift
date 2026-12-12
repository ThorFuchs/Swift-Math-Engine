import CoreGraphics
import CoreText
import SwiftMathModel
import SwiftMathNativeContracts

/// Execution evidence only. Does not upgrade layout, parsing or comparison status.
package struct QuartzDrawReceipt: Sendable {
    package let displayList: DisplayList
    package let fontUses: [FontUseReceipt]
    package let operationCount: Int
}

/// Synchronous; call on the NativeFontAccess owner's execution context.
/// No font handle escapes its verified callback. Foreground is caller-supplied.
package enum QuartzRenderer {
    package static let revision = "W01.D.quartz.v1"

    @discardableResult
    package static func draw(_ list: DisplayList, in context: CGContext,
                            fonts: any NativeFontAccess, viewport: RenderedFormula.Viewport,
                            coordinates: RenderedFormula.Coordinates, foreground: CGColor) throws -> QuartzDrawReceipt {
        guard list.resources == fonts.closure else {
            throw QuartzDrawingError(code: .resourceMismatch, message: "Display list/provider closure mismatch")
        }
        guard viewport.metrics == list.metrics else {
            throw QuartzDrawingError(code: .invalidNotation, message: "Viewport belongs to different formula metrics")
        }
        // Resolve every font before painting. Providers may still fail during execution;
        // a throwing draw invalidates that destination and returns no success receipt.
        for operation in list.operations {
            if case .glyphs(let run) = operation { _ = try access(run, list: list, fonts: fonts) { _ in } }
        }

        let textMatrix = context.textMatrix
        let textPosition = context.textPosition
        let callerPath = context.path
        context.saveGState()
        var depth = 0
        defer {
            while depth > 0 { context.restoreGState(); depth -= 1 }
            context.restoreGState()
            context.textMatrix = textMatrix
            context.textPosition = textPosition
            context.beginPath()
            if let callerPath { context.addPath(callerPath) }
        }
        context.concatenate(viewport.transform(to: coordinates))
        context.setFillColor(foreground)
        context.setTextDrawingMode(.fill)
        var uses: [FontUseReceipt] = []
        for operation in list.operations {
            switch operation {
            case .pushState:
                context.saveGState(); depth += 1
            case .popState:
                context.restoreGState(); depth -= 1
            case .setFillColor(let color):
                context.setFillColor(red: CGFloat(color.red) / 255, green: CGFloat(color.green) / 255,
                                     blue: CGFloat(color.blue) / 255, alpha: CGFloat(color.alpha) / 255)
            case .transform(let t):
                context.concatenate(CGAffineTransform(a: t.a, b: t.b, c: t.c, d: t.d,
                    tx: t.translation.x.value, ty: t.translation.y.value))
            case .clip(let rect): context.clip(to: rect.cgRect)
            case .fillRule(let rect, _): context.fill(rect.cgRect)
            case .fillPath(let elements, _):
                context.beginPath()
                context.addPath(path(elements))
                context.fillPath(using: .winding)
            case .glyphs(let run):
                let receipt = try access(run, list: list, fonts: fonts) { font in
                    context.textMatrix = .identity
                    context.textPosition = .zero
                    let glyphs = run.glyphs.map { CGGlyph($0.glyph.rawValue) }
                    let positions = run.glyphs.map { $0.position.cgPoint }
                    CTFontDrawGlyphs(font, glyphs, positions, glyphs.count, context)
                }
                uses.append(receipt)
            }
        }
        return QuartzDrawReceipt(displayList: list, fontUses: uses, operationCount: list.operations.count)
    }

    private static func access(_ run: GlyphRun, list: DisplayList, fonts: any NativeFontAccess,
                               body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        guard let expected = list.resources.fonts.first(where: { $0.id == run.font }) else {
            throw QuartzDrawingError(code: .resourceMismatch, message: "Unknown display-list font")
        }
        var callbacks = 0
        let receipt: FontUseReceipt
        do {
            receipt = try fonts.withVerifiedFont(run.font, pointSize: run.pointSize) { font in
                callbacks += 1
                guard callbacks == 1, CTFontGetSize(font) == run.pointSize.value,
                      CTFontCopyPostScriptName(font) as String == expected.postScriptName,
                      CTFontGetGlyphCount(font) == expected.glyphCount,
                      CTFontGetUnitsPerEm(font) == expected.unitsPerEm,
                      CTFontGetMatrix(font).isIdentity else {
                    throw QuartzDrawingError(code: .resourceMismatch, message: "Native font callback identity/size/matrix mismatch")
                }
                guard run.glyphs.allSatisfy({ $0.glyph.rawValue > 0 &&
                    Int($0.glyph.rawValue) < CTFontGetGlyphCount(font) }) else {
                    throw QuartzDrawingError(code: .missingGlyph, message: "Missing or out-of-range native glyph")
                }
                try body(font)
            }
        } catch let failure as QuartzDrawingError { throw failure }
        catch { throw QuartzDrawingError(code: .resourceMismatch, message: "Native font access failed: \(error)") }
        guard callbacks == 1, receipt.resource == expected, receipt.pointSize == run.pointSize else {
            throw QuartzDrawingError(code: .resourceMismatch, message: "Native font callback/receipt mismatch")
        }
        return receipt
    }

    private static func path(_ elements: [PathElement]) -> CGPath {
        let path = CGMutablePath()
        for element in elements {
            switch element {
            case .move(let p): path.move(to: p.cgPoint)
            case .line(let p): path.addLine(to: p.cgPoint)
            case .cubic(let c1, let c2, let end):
                path.addCurve(to: end.cgPoint, control1: c1.cgPoint, control2: c2.cgPoint)
            case .close: path.closeSubpath()
            }
        }
        return path
    }
}

private extension MathPoint {
    var cgPoint: CGPoint { CGPoint(x: x.value, y: y.value) }
}
private extension MathRect {
    var cgRect: CGRect { CGRect(origin: origin.cgPoint, size: CGSize(width: width.value, height: height.value)) }
}
