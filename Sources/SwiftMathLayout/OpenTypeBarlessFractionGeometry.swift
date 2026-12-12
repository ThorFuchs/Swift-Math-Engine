import SwiftMathModel
import SwiftMathFontData

/// Real MATH stack constants, not a fraction rule set with thickness zeroed.
struct OpenTypeStackParameters {
    let topShift, bottomShift, gap: Double

    init(data: OpenTypeFontData, size: DrawingPoints, display: Bool) throws {
        func p(_ field: OpenTypeFontData.LengthField) throws -> Double {
            try data.points(data.length(field),at:size).value
        }
        try self.init(topShift:p(display ? .stackTopDisplayStyleShiftUp:.stackTopShiftUp),
            bottomShift:p(display ? .stackBottomDisplayStyleShiftDown:.stackBottomShiftDown),
            gap:p(display ? .stackDisplayStyleGapMin:.stackGapMin))
    }

    // Independent arithmetic controls cannot create a prepared font snapshot.
    init(topShift: Double, bottomShift: Double, gap: Double) throws {
        guard [topShift,bottomShift,gap].allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw OpenTypeDecodeFailure.unsupported("Invalid OpenType barless stack constants")
        }
        self.topShift = topShift; self.bottomShift = bottomShift; self.gap = gap
    }
}

/// New structural kernel only. Callers supply the exact logical padding policy;
/// zero ink/width does not discard that padding or the children's logical box.
/// Delimiter planning and source-authenticated styles/units remain outside it.
enum OpenTypeBarlessFractionGeometry {
    struct Plan {
        let advance, numeratorX, numeratorRise, denominatorX, denominatorDrop: Double
        let logicalBottom, logicalTop: Double
    }

    static func plan(numerator n: OpenTypeFractionExtent, denominator d: OpenTypeFractionExtent,
                     parameters p: OpenTypeStackParameters,
                     leftPadding: Double, rightPadding: Double) throws -> Plan {
        guard [leftPadding,rightPadding].allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw ContractError.invalid("Invalid OpenType fraction logical padding")
        }
        var rise = p.topShift, drop = p.bottomShift
        let initialGap = (n.bottom+rise)-(d.top-drop)
        let missing = p.gap-initialGap
        guard initialGap.isFinite, missing.isFinite else {
            throw ContractError.limitExceeded("Unrepresentable OpenType barless stack gap")
        }
        if missing > 0 {
            let upper = missing/2
            rise += upper; drop += missing-upper
        }
        // Certify the actual placement arithmetic. Directed rounding handles a
        // representational underfill; no epsilon, smaller required gap or loop
        // proportional to input size is accepted.
        var certified = false
        for _ in 0..<4 {
            let actual = (n.bottom+rise)-(d.top-drop)
            guard actual.isFinite, rise.isFinite, drop.isFinite else {
                throw ContractError.limitExceeded("Unrepresentable OpenType barless placement")
            }
            if actual >= p.gap { certified = true; break }
            drop = drop.nextUp
        }
        guard certified else { throw ContractError.limitExceeded("OpenType barless gap cannot be represented") }
        let coreWidth = max(n.advance,d.advance)
        let width = leftPadding+coreWidth+rightPadding
        let nx = leftPadding+(coreWidth-n.advance)/2, dx = leftPadding+(coreWidth-d.advance)/2
        let top = max(n.top+rise,d.top-drop), bottom = min(n.bottom+rise,d.bottom-drop)
        guard [width,nx,dx,top,bottom].allSatisfy(\.isFinite), top >= bottom,
              width >= coreWidth, width >= leftPadding, width >= rightPadding else {
            throw ContractError.limitExceeded("Unrepresentable OpenType barless fraction extent")
        }
        return .init(advance:width,numeratorX:nx,numeratorRise:rise,denominatorX:dx,
            denominatorDrop:drop,logicalBottom:bottom,logicalTop:top)
    }
}
