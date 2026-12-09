import SwiftMathModel

/// Ready glyph selection for a non-stretchy large operator in display style.
/// The requested MATH minimum and any shortfall remain explicit; physicalPlan
/// describes only the selected glyph's real extent, never a claimed minimum fit.
package struct OpenTypeDisplayOperatorPlan: Encodable, Sendable {
    package enum Reason: String, Encodable, Sendable {
        case firstVariantMeetingMinimum, largestNonBaseVariantBelowMinimum
    }
    package let policy: String
    package let requestedMinimum: FontDesignUnits
    package let meetsMinimum: Bool
    package let reason: Reason
    package let physicalPlan: OpenTypeStretchPlan
}

/// MathML Core3.2.4.3 largeop policy, applied to the native MATH backend:
/// first ready variant meeting DisplayOperatorMinHeight; otherwise largest
/// non-base ready glyph. No font fallback, outline scaling or assembly growth.
/// https://www.w3.org/TR/mathml-core/#layout-of-operators
package enum OpenTypeDisplayOperatorPlanner {
    package static let policy = "W23.C.display-operator.ready-variant.v1"

    package static func plan(construction c: OpenTypeGlyphConstruction, minimum: FontDesignUnits,
                            limits: OpenTypeStretchLimits = .standard) throws -> OpenTypeDisplayOperatorPlan {
        guard c.key.direction == .vertical else { throw OpenTypeStretchFailure.unsupportedDirection }
        guard minimum.value.isFinite, minimum.value >= 0 else { throw OpenTypeStretchFailure.invalidTarget }
        guard minimum.value <= OpenTypeStretchLimits.maximumTarget else { throw OpenTypeStretchFailure.budget("operator minimum") }
        guard c.variants.count <= OpenTypeStretchLimits.maximumVariants else { throw OpenTypeStretchFailure.budget("operator variants") }
        var firstFit: Int?, largestNonBase: Int?, previous = 0.0, work = 0
        for (i,v) in c.variants.enumerated() {
            guard work < limits.work else { throw OpenTypeStretchFailure.budget("operator work") }
            work += 1
            guard v.glyph.rawValue > 0, v.glyph.rawValue < c.key.font.glyphCount,
                  v.advance.value.isFinite, v.advance.value > 0, v.advance.value >= previous else {
                throw OpenTypeStretchFailure.invalidConstruction("operator variant glyph/advance/order")
            }
            previous = v.advance.value
            if firstFit == nil, v.advance.value >= minimum.value { firstFit = i }
            if v.glyph != c.key.baseGlyph { largestNonBase = i }
        }
        guard let index = firstFit ?? largestNonBase else { throw OpenTypeStretchFailure.insufficientConstruction }
        let selected = c.variants[index]
        let meetsMinimum = selected.advance.value >= minimum.value
        let physical = OpenTypeStretchPlan(policy:policy,constructionKey:c.key,target:selected.advance,
            extent:selected.advance,minimumExtent:selected.advance,maximumExtent:selected.advance,
            kind:.variant,variantIndex:index,repeatCountPerExtender:0,
            glyphs:[.init(glyph:selected.glyph,sourcePartIndex:nil,copyIndex:0,offset:.zero,fullAdvance:selected.advance)],
            overlaps:[],maximumUniformOverlap:nil,italicCorrection:selected.italicCorrection,workEntries:work)
        return .init(policy:policy,requestedMinimum:minimum,meetsMinimum:meetsMinimum,
            reason:meetsMinimum ? .firstVariantMeetingMinimum:.largestNonBaseVariantBelowMinimum,physicalPlan:physical)
    }
}
