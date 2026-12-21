#if canImport(SwiftMathAppleFonts)
import CoreGraphics
import CoreText
import SwiftMathModel
import SwiftMathNativeContracts

/// Resolves each outline inside the same verified owner scope used by Quartz.
/// No CTFont or CGPath escapes; the portable serializer receives value geometry.
enum SVGFontOutlines {
    static func resolve(_ expected: FontResource, size: DrawingPoints, glyph: GlyphID,
                        fonts: any NativeFontAccess) throws -> [PathElement] {
        var calls = 0
        var result: [PathElement] = []
        let receipt = try fonts.withVerifiedFont(expected.id, pointSize: size) { font in
            calls += 1
            guard calls == 1, CTFontGetSize(font) == size.value,
                  CTFontCopyPostScriptName(font) as String == expected.postScriptName,
                  CTFontGetGlyphCount(font) == expected.glyphCount,
                  CTFontGetUnitsPerEm(font) == expected.unitsPerEm,
                  CTFontGetMatrix(font).isIdentity,
                  glyph.rawValue > 0, Int(glyph.rawValue) < CTFontGetGlyphCount(font) else {
                throw ContractError.invalid("SVG font callback identity, size or glyph mismatch")
            }
            #if SWIFT_MATH_TYPOGRAPHY_OUTLINES
            if let face = try TypographyOutlines.face(for: expected) {
                result = try TypographyOutlines.path(face, glyph: glyph, size: size, unitsPerEm: Double(expected.unitsPerEm))
                return
            }
            #endif
            var nativeGlyph = CGGlyph(glyph.rawValue)
            guard let path = CTFontCreatePathForGlyph(font, nativeGlyph, nil) else {
                let bounds = CTFontGetBoundingRectsForGlyphs(font, .default, &nativeGlyph, nil, 1)
                guard bounds.isEmpty || bounds.isNull else { throw ContractError.invalid("Glyph has ink but no vector outline") }
                return
            }
            var current = CGPoint.zero, start = CGPoint.zero, valid = true
            func point(_ p: CGPoint) -> MathPoint? {
                guard let x = try? DrawingPoints(p.x), let y = try? DrawingPoints(p.y) else { valid = false; return nil }
                return .init(x: x, y: y)
            }
            path.applyWithBlock { item in
                guard valid else { return }
                let element = item.pointee
                switch element.type {
                case .moveToPoint:
                    current = element.points[0]; start = current
                    if let p = point(current) { result.append(.move(p)) }
                case .addLineToPoint:
                    current = element.points[0]
                    if let p = point(current) { result.append(.line(p)) }
                case .addQuadCurveToPoint:
                    let control = element.points[0], end = element.points[1]
                    let c1 = CGPoint(x: current.x + (control.x - current.x) * (2.0 / 3.0), y: current.y + (control.y - current.y) * (2.0 / 3.0))
                    let c2 = CGPoint(x: end.x + (control.x - end.x) * (2.0 / 3.0), y: end.y + (control.y - end.y) * (2.0 / 3.0))
                    if let a = point(c1), let b = point(c2), let c = point(end) { result.append(.cubic(control1: a, control2: b, end: c)) }
                    current = end
                case .addCurveToPoint:
                    let end = element.points[2]
                    if let a = point(element.points[0]), let b = point(element.points[1]), let c = point(end) { result.append(.cubic(control1: a, control2: b, end: c)) }
                    current = end
                case .closeSubpath: result.append(.close); current = start
                @unknown default: valid = false
                }
            }
            guard valid else { throw ContractError.invalid("Unsupported or nonfinite glyph outline") }
        }
        guard calls == 1, receipt.resource == expected, receipt.pointSize == size else {
            throw ContractError.invalid("SVG font receipt mismatch")
        }
        return result
    }
}
#endif
