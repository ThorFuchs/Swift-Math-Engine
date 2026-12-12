import SwiftMathModel
import SwiftMathFontData

struct OpenTypeLineParameters {
    let placement: DecorationPlacement
    let gap, extra: Double
    var thickness: Double

    init(data: OpenTypeFontData, size: DrawingPoints, placement: DecorationPlacement) throws {
        func p(_ field: OpenTypeFontData.LengthField) throws -> Double {
            try data.points(data.length(field),at:size).value
        }
        let above = placement == .above
        try self.init(placement:placement,gap:p(above ? .overbarVerticalGap:.underbarVerticalGap),
            thickness:p(above ? .overbarRuleThickness:.underbarRuleThickness),
            extra:p(above ? .overbarExtraAscender:.underbarExtraDescender))
    }

    init(placement: DecorationPlacement, gap: Double, thickness: Double, extra: Double) throws {
        guard [gap,thickness,extra].allSatisfy(\.isFinite), gap >= 0, thickness > 0, extra >= 0 else {
            throw OpenTypeDecodeFailure.unsupported("Invalid OpenType line decoration constants")
        }
        self.placement = placement; self.gap = gap; self.thickness = thickness; self.extra = extra
    }
}

/// Only genuine rule decorations. A line segment, accent, arrow or brace cannot
/// enter this route and lose its real physical construction/attachment policy.
enum OpenTypeLineDecorationGeometry {
    struct Plan {
        let ruleBottom, ruleThickness, ruleWidth, logicalBottom, logicalTop: Double
        var paintsRule: Bool { ruleWidth > 0 }
    }

    static func plan(kind: DecorationKind, body: OpenTypeStructuralExtent,
                     parameters p: OpenTypeLineParameters) throws -> Plan {
        guard kind == .overline || kind == .underline, kind.placement == p.placement else {
            throw OpenTypeDecodeFailure.unsupported("Decoration requires its actual glyph or matching rule policy")
        }
        let ruleBottom: Double, ruleTop: Double, top: Double, bottom: Double
        if p.placement == .above {
            ruleBottom = body.top+p.gap; ruleTop = ruleBottom+p.thickness
            top = ruleTop+p.extra; bottom = body.bottom
        } else {
            ruleTop = body.bottom-p.gap; ruleBottom = ruleTop-p.thickness
            bottom = ruleBottom-p.extra; top = body.top
        }
        guard [ruleBottom,ruleTop,top,bottom].allSatisfy(\.isFinite), ruleTop > ruleBottom, top >= bottom else {
            throw ContractError.limitExceeded("Unrepresentable OpenType line decoration")
        }
        return .init(ruleBottom:ruleBottom,ruleThickness:p.thickness,ruleWidth:body.advance,
            logicalBottom:bottom,logicalTop:top)
    }
}
