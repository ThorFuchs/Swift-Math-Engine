import SwiftMathModel

/// Exact E post-dtls ink policy. No source interpretation, pixel correction or
/// logical-height shortcut. Equivalent scaled comparison avoids manufacturing
/// an above-threshold value by a round trip through drawing-point arithmetic.
enum OpenTypeAccentPhysicalPolicy {
    struct Height {
        let inkTop: FontDesignUnits
        let flatten: Bool
    }
    static func height(inkTop: Double?, nucleusSize: DrawingPoints, unitsPerEm: UInt16,
                       threshold: FontDesignUnits) throws -> Height? {
        guard let inkTop else { return nil }
        let scale = nucleusSize.value/Double(unitsPerEm)
        let thresholdPoints = threshold.value*scale
        guard inkTop.isFinite, scale.isFinite, scale > 0, threshold.value >= 0,
              thresholdPoints.isFinite, threshold.value == 0 || thresholdPoints > 0 else {
            throw ContractError.limitExceeded("Unrepresentable post-dtls accent height")
        }
        return try .init(inkTop:FontDesignUnits(inkTop/scale),flatten:inkTop > thresholdPoints)
    }
}
