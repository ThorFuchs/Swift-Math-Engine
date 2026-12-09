import SwiftMathModel

/// Finite typed explicit-space conversion for the STIX path. The caller supplies
/// the actual MATH-scaled local em and nominal text em, never KaTeX parameters.
/// Source selection/validation belongs to E/B; this does not activate a profile.
enum OpenTypeExplicitSpaceGeometry {
    static func advance(_ glue: MathGlueIntent, localSize: DrawingPoints) throws -> Double {
        try convert(glue.mu, em: localSize.value, divisor: 18)
    }

    static func advance(_ space: ExplicitSpaceIntent, localSize: DrawingPoints,
                        nominalSize: DrawingPoints) throws -> Double {
        switch space.unit {
        case .mu: try convert(space.value, em: localSize.value, divisor: 18)
        // The pinned em commands are text-size units, independent of math style.
        case .em: try convert(space.value, em: nominalSize.value, divisor: 1)
        }
    }

    private static func convert(_ coefficient: Double, em: Double, divisor: Double) throws -> Double {
        guard em.isFinite, em > 0, em <= 4096 else {
            throw ContractError.invalid("Explicit OpenType space requires a finite supported em size")
        }
        let advance = coefficient / divisor * em
        guard advance.isFinite, advance != 0 || coefficient == 0 else {
            throw ContractError.limitExceeded("Unrepresentable explicit OpenType space")
        }
        return advance
    }
}
