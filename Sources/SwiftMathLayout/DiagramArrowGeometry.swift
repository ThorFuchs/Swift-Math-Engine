import SwiftMathModel
import SwiftMathFontData

/// cd.ts's vertical arrows with katex.css: a \Big arrow in a relatively
/// positioned box, a zero-size script label absolutely placed on either side.
/// Units are the caller's absolute ones, y up, the arrow's origin at 0.
enum DiagramArrowGeometry {
    struct Label {
        let x, baseline: Double
    }

    /// `.cd-label-left { right: calc(50% + 0.3em) }` and `.cd-label-right
    /// { left: calc(50% + 0.3em) }`, in the label's own em; `bottom` is
    /// `0.8 - label.depth` in that em, the depth in the arrow's em (cdlabel's
    /// htmlBuilder mixes the two). The label's baseline then sits above its
    /// box's bottom by the deeper of its ink and its CSS line box, whose depth
    /// `strut` (in label em) follows from line-height 1.2 and the fonts' hhea.
    static func label(left: Bool, width: Double, depth: Double, arrowWidth: Double, arrowDepth: Double,
                      em: Double, labelEm: Double, strut: Double) throws -> Label {
        let x = left ? arrowWidth / 2 - 0.3 * labelEm - width : arrowWidth / 2 + 0.3 * labelEm
        let bottom = -arrowDepth + (0.8 - depth / em) * labelEm
        let baseline = bottom + max(strut * labelEm, depth)
        try FeatureGeometry.finite([x, baseline])
        return .init(x: x, baseline: baseline)
    }

    /// The CSS line-box depth, `descent + (1.2 - (ascent + descent)) / 2`
    /// from each KaTeX font's hhea, of a line set in these faces: the label
    /// span's own KaTeX_Main strut and every face its content uses.
    static func strut(faces: Set<KaTeXFace>) -> Double {
        faces.reduce(lineDepth[.main] ?? 0) { max($0, lineDepth[$1] ?? 0) }
    }

    /// For a label laid out in an OpenType face: the KaTeX line box of a
    /// math italic label, the common case.
    static let openTypeStrut = 0.3505

    private static let lineDepth: [KaTeXFace: Double] = [
        .main: 0.2845, .mathItalic: 0.3505, .mathBoldItalic: 0.3455, .mainItalic: 0.35, .mainBold: 0.2585,
        .mainBoldItalic: 0.3445, .ams: 0.33, .caligraphic: 0.277, .caligraphicBold: 0.262, .script: 0.3895,
        .fraktur: 0.358, .frakturBold: 0.3505, .sansSerif: 0.35, .sansSerifBold: 0.35, .sansSerifItalic: 0.3495,
        .typewriter: 0.3675, .size1: 0.35, .size2: 0.351, .size3: 0.35, .size4: 0.35]
}

extension Worker {
    /// cd.ts cdArrow's vertical arrow: the \Big arrow with its two labels.
    func diagramVerticalArrow(_ node: NotationNode, arrow: Box, left: Box, right: Box, style: Style) throws -> Box {
        let em = nominal * style.multiplier, labelEm = nominal * style.sup.multiplier
        var result = Box()
        result.add(arrow, x: 0, y: 0)
        for (label, isLeft) in [(left, true), (right, false)] {
            var faces = Set<KaTeXFace>()
            for primitive in label.primitives { if case .glyph(let face, _, _, _, _, _) = primitive { faces.insert(face) } }
            let place = try DiagramArrowGeometry.label(left: isLeft, width: label.width, depth: label.depth,
                arrowWidth: arrow.width, arrowDepth: arrow.depth, em: em, labelEm: labelEm,
                strut: DiagramArrowGeometry.strut(faces: faces))
            var placed = label
            placed.fragments = nil
            result.add(placed, x: place.x, y: place.baseline)
        }
        result.width = arrow.width; result.height = arrow.height; result.depth = arrow.depth
        result.atom = .ordinary
        return result
    }
}
