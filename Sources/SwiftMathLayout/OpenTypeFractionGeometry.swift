import SwiftMathModel
import SwiftMathFontData

/// Finite O2 ruled-fraction policy, frozen before output review in C17/Policy.
/// Parameters are drawing points converted once from the active local MATH size.
struct OpenTypeFractionParameters {
    let axis, thickness, numeratorShift, denominatorShift, numeratorGap, denominatorGap: Double

    init(data: OpenTypeFontData, size: DrawingPoints, display: Bool) throws {
        func p(_ field: OpenTypeFontData.LengthField) throws -> Double {
            try data.points(data.length(field),at:size).value
        }
        try self.init(axis:p(.axisHeight),thickness:p(.fractionRuleThickness),
            numeratorShift:p(display ? .fractionNumeratorDisplayStyleShiftUp : .fractionNumeratorShiftUp),
            denominatorShift:p(display ? .fractionDenominatorDisplayStyleShiftDown : .fractionDenominatorShiftDown),
            numeratorGap:p(display ? .fractionNumDisplayStyleGapMin : .fractionNumeratorGapMin),
            denominatorGap:p(display ? .fractionDenomDisplayStyleGapMin : .fractionDenominatorGapMin))
    }

    // Internal point-vector seam for independent tests; no trusted font snapshot
    // or preparation identity can be constructed from these synthetic parameters.
    init(axis: Double, thickness: Double, numeratorShift: Double, denominatorShift: Double,
         numeratorGap: Double, denominatorGap: Double) throws {
        guard axis.isFinite, thickness.isFinite, thickness > 0,
              [numeratorShift,denominatorShift,numeratorGap,denominatorGap].allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw OpenTypeDecodeFailure.unsupported("O2 requires finite positive rule and nonnegative fraction shifts/gaps")
        }
        self.axis = axis; self.thickness = thickness
        self.numeratorShift = numeratorShift; self.denominatorShift = denominatorShift
        self.numeratorGap = numeratorGap; self.denominatorGap = denominatorGap
    }
}

struct OpenTypeFractionExtent {
    let advance, bottom, top: Double
    init(advance: Double, bottom: Double, top: Double) throws {
        guard advance.isFinite, advance >= 0, bottom.isFinite, top.isFinite, top >= bottom else {
            throw ContractError.invalid("Invalid O2 child advance/logical-and-ink envelope")
        }
        self.advance = advance; self.bottom = bottom; self.top = top
    }
}

enum OpenTypeFractionGeometry {
    struct Plan {
        let advance, numeratorX, numeratorRise, denominatorX, denominatorDrop: Double
        let ruleBottom, ruleThickness, logicalBottom, logicalTop: Double
        var paintsRule: Bool { advance > 0 }
    }

    static func plan(numerator n: OpenTypeFractionExtent, denominator d: OpenTypeFractionExtent,
                     parameters p: OpenTypeFractionParameters) throws -> Plan {
        let barBottom = p.axis - p.thickness / 2
        let barTop = p.axis + p.thickness / 2
        let u = max(p.numeratorShift,barTop + p.numeratorGap - n.bottom)
        let v = max(p.denominatorShift,d.top - barBottom + p.denominatorGap)
        let width = max(n.advance,d.advance)
        let nx = (width - n.advance) / 2, dx = (width - d.advance) / 2
        let top = max(n.top + u,max(d.top - v,barTop))
        let bottom = min(n.bottom + u,min(d.bottom - v,barBottom))
        guard p.thickness / 2 > 0, barTop > barBottom,
              [barBottom,barTop,u,v,width,nx,dx,top,bottom].allSatisfy(\.isFinite),
              top >= bottom else { throw ContractError.limitExceeded("Unrepresentable O2 fraction geometry") }
        return .init(advance:width,numeratorX:nx,numeratorRise:u,denominatorX:dx,denominatorDrop:v,
            ruleBottom:barBottom,ruleThickness:p.thickness,logicalBottom:bottom,logicalTop:top)
    }
}
