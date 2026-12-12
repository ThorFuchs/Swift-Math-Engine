import SwiftMathModel
import SwiftMathFontData

/// The pinned units.ts vocabulary at the selected default ten-TeX-point em.
/// Absolute units and em/ex refer to nominal text size; mu uses the actual local
/// MATH size. Native ex is the verified font's OS/2.sxHeight, not KaTeX metrics.
enum OpenTypeSourceLength {
    static func points(_ length: FeatureLength, nominal: DrawingPoints, local: DrawingPoints,
                       data: OpenTypeFontData, settings: LayoutSettings) throws -> Double {
        guard length.value.isFinite, abs(length.value) <= AuthoringContract.maximumLengthMagnitude,
              nominal.value > 0, nominal.value <= 4096, local.value > 0, local.value <= 4096 else {
            throw ContractError.limitExceeded("OpenType authored length value/size bounds")
        }
        let unit: Double
        switch length.unit {
        case .em: unit = nominal.value
        case .mu: unit = local.value/18
        case .ex:
            guard let height = data.typographicXHeight(), height.value > 0 else {
                throw OpenTypeDecodeFailure.unsupported("Native ex requires actual positive OS/2.sxHeight")
            }
            unit = try data.points(height,at:nominal).value
        case .pt: unit = nominal.value/10
        case .mm: unit = (7227.0/2540)/10*nominal.value
        case .cm: unit = (7227.0/254)/10*nominal.value
        case .in: unit = 72.27/10*nominal.value
        case .bp, .px: unit = (803.0/800)/10*nominal.value
        case .pc: unit = 12.0/10*nominal.value
        case .dd: unit = (1238.0/1157)/10*nominal.value
        case .cc: unit = (14856.0/1157)/10*nominal.value
        case .nd: unit = (685.0/642)/10*nominal.value
        case .nc: unit = (1370.0/107)/10*nominal.value
        case .sp: unit = (1.0/65536)/10*nominal.value
        }
        let result = length.value*unit
        guard result.isFinite, unit > 0, length.value == 0 || result != 0 else {
            throw ContractError.limitExceeded("Unrepresentable OpenType authored length")
        }
        // units.ts calculateSize: at most maxSize ems of the current size.
        return settings.capped(result, em: local.value)
    }

    static func points(_ length: TableLength, nominal: DrawingPoints, local: DrawingPoints,
                       data: OpenTypeFontData, settings: LayoutSettings) throws -> Double {
        let unit: FeatureLengthUnit
        switch length.unit { case .pt: unit = .pt; case .em: unit = .em; case .ex: unit = .ex }
        return try points(FeatureLength(value:length.value,unit:unit),nominal:nominal,local:local,data:data,settings:settings)
    }
}
