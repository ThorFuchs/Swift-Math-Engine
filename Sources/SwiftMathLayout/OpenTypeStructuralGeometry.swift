import SwiftMathModel
import SwiftMathFontData

enum OpenTypeConstructionScale {
    /// Directed inverse scaling. A rounded DU target must never select a sign
    /// whose converted fullAdvance is shorter than the requested point extent.
    static func targetAtLeast(_ points: Double, size: DrawingPoints, unitsPerEm: UInt16) throws -> FontDesignUnits {
        guard points.isFinite, points >= 0, size.value > 0 else {
            throw ContractError.limitExceeded("Invalid OpenType construction target scale")
        }
        var value = points/size.value*Double(unitsPerEm)
        for _ in 0..<4 {
            let target = try FontDesignUnits(value)
            // Certify against the exact C conversion used for materialization.
            // (DU * size) / upem and DU * (size / upem) can differ by one ULP;
            // the shared Model helper is not this production scaling operation.
            if try OpenTypeFontData.scale(target,at:size,unitsPerEm:unitsPerEm).value >= points { return target }
            value = value.nextUp
        }
        throw ContractError.limitExceeded("Unrepresentable OpenType construction target scale")
    }
}

/// C-owned geometry input in drawing points, not a source/projection or a trusted
/// font snapshot. Routing and original logical ownership remain B/E contracts.
struct OpenTypeStructuralExtent {
    let advance, bottom, top: Double
    init(advance: Double, bottom: Double, top: Double) throws {
        guard advance.isFinite, advance >= 0, bottom.isFinite, top.isFinite, top >= bottom else {
            throw ContractError.invalid("Invalid OpenType structural extent")
        }
        self.advance = advance; self.bottom = bottom; self.top = top
    }
}

struct OpenTypeRadicalParameters {
    let gap, extraAscender, kernBeforeDegree, kernAfterDegree, degreeRaise: Double
    var thickness: Double
    init(data: OpenTypeFontData, size: DrawingPoints, display: Bool) throws {
        func p(_ field: OpenTypeFontData.LengthField) throws -> Double {
            try data.points(data.length(field),at:size).value
        }
        try self.init(gap:p(display ? .radicalDisplayStyleVerticalGap:.radicalVerticalGap),
            thickness:p(.radicalRuleThickness),extraAscender:p(.radicalExtraAscender),
            kernBeforeDegree:p(.radicalKernBeforeDegree),kernAfterDegree:p(.radicalKernAfterDegree),
            degreeRaise:Double(data.radicalDegreeBottomRaisePercentage().value)/100)
    }
    // Internal point-vector seam for pure controls; never prepares native glyphs.
    init(gap: Double, thickness: Double, extraAscender: Double,
         kernBeforeDegree: Double, kernAfterDegree: Double, degreeRaise: Double) throws {
        guard [gap,thickness,extraAscender,kernBeforeDegree,kernAfterDegree,degreeRaise].allSatisfy(\.isFinite),
              gap >= 0, thickness > 0, extraAscender >= 0, (0...1).contains(degreeRaise) else {
            throw OpenTypeDecodeFailure.unsupported("Invalid OpenType radical constants")
        }
        self.gap = gap; self.thickness = thickness; self.extraAscender = extraAscender
        self.kernBeforeDegree = kernBeforeDegree; self.kernAfterDegree = kernAfterDegree; self.degreeRaise = degreeRaise
    }
}

/// New structural policy only. Not called by the immutable O1/O1v2/O2/O3 route.
/// The sign is top-aligned with the overbar; excess ready-variant/assembly extent
/// extends below it. Real glyph ink is unioned separately by the caller.
enum OpenTypeRadicalGeometry {
    struct Plan {
        let advance, radicalX, radicalBottom, bodyX, ruleBottom, ruleThickness, ruleWidth: Double
        let degreeX, degreeBaseline: Double?
        let logicalBottom, logicalTop: Double
        var paintsRule: Bool { ruleWidth > 0 }
    }
    static func target(body: OpenTypeStructuralExtent, parameters p: OpenTypeRadicalParameters) throws -> Double {
        let height = body.top-body.bottom
        let result = height+p.gap+p.thickness
        guard height.isFinite, result.isFinite, result > 0, result >= height else {
            throw ContractError.limitExceeded("Unrepresentable OpenType radical target")
        }
        return result
    }
    static func plan(body: OpenTypeStructuralExtent, surdAdvance: Double, surdExtent: Double,
                     degree: OpenTypeStructuralExtent? = nil, parameters p: OpenTypeRadicalParameters) throws -> Plan {
        guard surdAdvance.isFinite, surdAdvance >= 0, surdExtent.isFinite,
              surdExtent >= (try target(body:body,parameters:p)) else {
            throw ContractError.invalid("Insufficient OpenType radical construction extent")
        }
        let ruleBottom = body.top+p.gap, ruleTop = ruleBottom+p.thickness
        let radicalBottom = ruleTop-surdExtent
        var radicalX = 0.0, degreeX: Double?, degreeBaseline: Double?
        var bottom = min(body.bottom,radicalBottom), top = max(body.top,ruleTop+p.extraAscender)
        if let degree {
            let before = max(0,p.kernBeforeDegree), after = max(-degree.advance,p.kernAfterDegree)
            radicalX = before+degree.advance+after
            let baseline = radicalBottom+p.degreeRaise*surdExtent-degree.bottom
            degreeX = before; degreeBaseline = baseline
            bottom = min(bottom,baseline+degree.bottom); top = max(top,baseline+degree.top)
        }
        let bodyX = radicalX+surdAdvance, advance = bodyX+body.advance
        guard [ruleBottom,ruleTop,radicalBottom,radicalX,bodyX,advance,bottom,top].allSatisfy(\.isFinite),
              degreeBaseline.map(\.isFinite) ?? true, ruleTop > ruleBottom, radicalX >= 0, top >= bottom else {
            throw ContractError.limitExceeded("Unrepresentable OpenType radical geometry")
        }
        return .init(advance:advance,radicalX:radicalX,radicalBottom:radicalBottom,bodyX:bodyX,
            ruleBottom:ruleBottom,ruleThickness:p.thickness,ruleWidth:body.advance,
            degreeX:degreeX,degreeBaseline:degreeBaseline,logicalBottom:bottom,logicalTop:top)
    }
}

struct OpenTypeLimitParameters {
    let upperGap, upperRise, lowerGap, lowerDrop: Double
    init(data: OpenTypeFontData, size: DrawingPoints) throws {
        func p(_ field: OpenTypeFontData.LengthField) throws -> Double {
            try data.points(data.length(field),at:size).value
        }
        try self.init(upperGap:p(.upperLimitGapMin),upperRise:p(.upperLimitBaselineRiseMin),
            lowerGap:p(.lowerLimitGapMin),lowerDrop:p(.lowerLimitBaselineDropMin))
    }
    init(upperGap: Double, upperRise: Double, lowerGap: Double, lowerDrop: Double) throws {
        guard [upperGap,upperRise,lowerGap,lowerDrop].allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw OpenTypeDecodeFailure.unsupported("Invalid OpenType limit constants")
        }
        self.upperGap = upperGap; self.upperRise = upperRise; self.lowerGap = lowerGap; self.lowerDrop = lowerDrop
    }
}

/// Both ink-gap and baseline-distance constraints apply. Upper/lower horizontal
/// attachments use opposite half italic corrections, then one shared translation
/// preserves the complete advance, including a limit wider than its base.
enum OpenTypeLimitGeometry {
    struct Plan {
        let advance, baseX, logicalBottom, logicalTop: Double
        let upperX, upperBaseline, lowerX, lowerBaseline: Double?
    }
    static func plan(base: OpenTypeStructuralExtent, upper: OpenTypeStructuralExtent?, lower: OpenTypeStructuralExtent?,
                     italicCorrection: Double, parameters p: OpenTypeLimitParameters) throws -> Plan {
        guard italicCorrection.isFinite else { throw ContractError.invalid("Nonfinite OpenType operator italic correction") }
        var left = 0.0, right = base.advance, bottom = base.bottom, top = base.top
        var ux: Double?, uy: Double?, lx: Double?, ly: Double?
        if let upper {
            let x = (base.advance-upper.advance)/2+italicCorrection/2
            let y = base.top+max(p.upperRise,p.upperGap-upper.bottom)
            ux = x; uy = y
            left = min(left,x); right = max(right,x+upper.advance)
            bottom = min(bottom,y+upper.bottom); top = max(top,y+upper.top)
        }
        if let lower {
            let x = (base.advance-lower.advance)/2-italicCorrection/2
            let y = base.bottom-max(p.lowerDrop,p.lowerGap+lower.top)
            lx = x; ly = y
            left = min(left,x); right = max(right,x+lower.advance)
            bottom = min(bottom,y+lower.bottom); top = max(top,y+lower.top)
        }
        let advance = right-left
        ux = ux.map { $0-left }; lx = lx.map { $0-left }
        guard [left,right,bottom,top,advance].allSatisfy(\.isFinite),
              [ux,uy,lx,ly].allSatisfy({ $0.map(\.isFinite) ?? true }), advance >= 0, top >= bottom else {
            throw ContractError.limitExceeded("Unrepresentable OpenType limit geometry")
        }
        return .init(advance:advance,baseX:-left,logicalBottom:bottom,logicalTop:top,
            upperX:ux,upperBaseline:uy,lowerX:lx,lowerBaseline:ly)
    }
}
