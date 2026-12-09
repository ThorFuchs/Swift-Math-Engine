import SwiftMathModel
import SwiftMathFontData

/// C-owned point-space side-script policy. Data decoding, Unicode projection and
/// actual glyph observations are separate; no compatibility font constants used.
struct OpenTypeScriptParameters {
    let up, upCramped, upperBottomMin, upperDropMax: Double
    let down, lowerTopMax, lowerDropMin: Double
    let gapMin, upperBottomMaxWithLower, spaceAfter: Double

    init(data: OpenTypeFontData, size: DrawingPoints) throws {
        func length(_ field: OpenTypeFontData.LengthField) throws -> Double {
            try data.points(data.length(field),at:size).value
        }
        up = try length(.superscriptShiftUp); upCramped = try length(.superscriptShiftUpCramped)
        upperBottomMin = try length(.superscriptBottomMin); upperDropMax = try length(.superscriptBaselineDropMax)
        down = try length(.subscriptShiftDown); lowerTopMax = try length(.subscriptTopMax)
        lowerDropMin = try length(.subscriptBaselineDropMin); gapMin = try length(.subSuperscriptGapMin)
        upperBottomMaxWithLower = try length(.superscriptBottomMaxWithSubscript); spaceAfter = try length(.spaceAfterScript)
        try validate()
    }

    // Internal point-vector construction for independent geometry tests, never a
    // public route to forge a font-data or native-preparation snapshot.
    init(up: Double, upCramped: Double, upperBottomMin: Double, upperDropMax: Double,
         down: Double, lowerTopMax: Double, lowerDropMin: Double, gapMin: Double,
         upperBottomMaxWithLower: Double, spaceAfter: Double) throws {
        self.up = up; self.upCramped = upCramped; self.upperBottomMin = upperBottomMin; self.upperDropMax = upperDropMax
        self.down = down; self.lowerTopMax = lowerTopMax; self.lowerDropMin = lowerDropMin
        self.gapMin = gapMin; self.upperBottomMaxWithLower = upperBottomMaxWithLower; self.spaceAfter = spaceAfter
        try validate()
    }
    private func validate() throws {
        guard [up,upCramped,upperBottomMin,upperDropMax,down,lowerTopMax,lowerDropMin,gapMin,upperBottomMaxWithLower,spaceAfter]
            .allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw OpenTypeDecodeFailure.unsupported("O1 requires finite nonnegative side-script constants")
        }
    }
}

struct OpenTypeScriptExtent {
    let bottom, top: Double
    let scalar: Bool
    init(bottom: Double, top: Double, scalar: Bool) throws {
        guard bottom.isFinite, top.isFinite, top >= bottom else { throw ContractError.invalid("Invalid OpenType ink extents") }
        self.bottom = bottom; self.top = top; self.scalar = scalar
    }
}

enum OpenTypeScriptGeometry {
    static let policy = OpenTypeMathContract.layoutPolicy
    struct Plan { let upperRise, lowerDrop: Double }

    static func vertical(base: OpenTypeScriptExtent, upper: OpenTypeScriptExtent?, lower: OpenTypeScriptExtent?,
                         cramped: Bool, parameters p: OpenTypeScriptParameters) throws -> Plan {
        var u = 0.0, d = 0.0
        if let upper {
            u = max(cramped ? p.upCramped : p.up, p.upperBottomMin - upper.bottom)
            if !base.scalar { u = max(u, base.top - p.upperDropMax) }
        }
        if let lower {
            d = max(p.down, lower.top - p.lowerTopMax)
            if !base.scalar { d = max(d, -base.bottom + p.lowerDropMin) }
        }
        if let upper, let lower {
            let shortage = max(0, p.gapMin - ((u + upper.bottom) - (lower.top - d)))
            let raise = min(shortage, max(0, p.upperBottomMaxWithLower - (u + upper.bottom)))
            u += raise; d += shortage - raise
        }
        guard u.isFinite, d.isFinite, u >= 0, d >= 0 else { throw ContractError.limitExceeded("Unrepresentable OpenType side-script placement") }
        return .init(upperRise:u,lowerDrop:d)
    }

    /// Microsoft MATH two-height minimum-sum procedure. Each closure receives a
    /// height relative to that glyph's own baseline, already in drawing points.
    /// Callers convert to that glyph's design units using its actual local size.
    /// A composite's own corner query is explicitly zero; scalar peers still query.
    static func horizontalKern(base: OpenTypeScriptExtent, script: OpenTypeScriptExtent,
                               shift: Double, upper: Bool,
                               baseKern: (Double) throws -> Double?, scriptKern: (Double) throws -> Double?) throws -> Double {
        guard shift.isFinite, shift >= 0 else { throw ContractError.invalid("Invalid OpenType script shift") }
        let contact = upper ? shift + script.bottom : -shift + script.top
        let baseEdge = upper ? base.top : base.bottom
        func b(_ y: Double) throws -> Double {
            if !base.scalar { return 0 }
            return try baseKern(y) ?? 0
        }
        func s(_ y: Double) throws -> Double {
            if !script.scalar { return 0 }
            return try scriptKern(y) ?? 0
        }
        let first = try b(contact) + s(upper ? script.bottom : script.top)
        let second = try b(baseEdge) + s(upper ? baseEdge - shift : baseEdge + shift)
        let result = min(first, second)
        guard first.isFinite, second.isFinite, result.isFinite else { throw ContractError.limitExceeded("Unrepresentable OpenType math kern") }
        return result
    }
}
