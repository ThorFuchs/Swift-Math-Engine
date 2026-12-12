import SwiftMathModel
import SwiftMathFontData

/// Pure conversion of validated finite coefficients to drawing points.
/// Semantic recipes/units and source grammar belong to the shared E/B contract.
/// No production call site is activated until its actual selection is released.
enum ExplicitSpaceGeometry {
    static func mu(_ value: Double, nominal: Double, style: Style) throws -> Double {
        try convert(value, factor: style.parameters.quad / 18 * style.multiplier, nominal: nominal)
    }

    /// units.ts: em and ex use the text style at the current size.
    static func textEm(_ value: Double, nominal: Double, style: Style) throws -> Double {
        let text = style.textUnits
        return try convert(value, factor: text.parameters.quad * text.multiplier, nominal: nominal)
    }

    static func textEx(_ value: Double, nominal: Double, style: Style) throws -> Double {
        let text = style.textUnits
        return try convert(value, factor: text.parameters.xHeight * text.multiplier, nominal: nominal)
    }

    static func texPoints(_ value: Double, nominal: Double) throws -> Double {
        try convert(value, factor: 1 / KaTeXParameters(style: .text).ptPerEm, nominal: nominal)
    }

    private static func convert(_ value: Double, factor: Double, nominal: Double) throws -> Double {
        guard value.isFinite, factor.isFinite, factor > 0, nominal.isFinite, nominal > 0 else {
            throw ContractError.invalid("Invalid finite explicit-space conversion")
        }
        let result = value * factor * nominal
        guard result.isFinite else { throw ContractError.limitExceeded("Nonfinite explicit-space extent") }
        return result
    }
}
