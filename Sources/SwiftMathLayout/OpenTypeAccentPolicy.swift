import SwiftMathModel
import SwiftMathFontData

/// Finite E25 physical interpretation of original logical decoration kinds.
/// Ten pinned combining accents plus E's explicit native U+20D7 vector policy;
/// no line-segment scalar, arbitrary cmap activation or KaTeX SVG substitute.
enum OpenTypeAccentPolicy {
    static func scalar(for kind: DecorationKind) throws -> UInt32 {
        let scalar: UInt32
        switch kind {
        case .grave: scalar = 0x0300
        case .acute: scalar = 0x0301
        case .hat, .widehat: scalar = 0x0302
        case .tilde, .widetilde, .utilde: scalar = 0x0303
        case .bar: scalar = 0x0304
        case .breve: scalar = 0x0306
        case .dot: scalar = 0x0307
        case .ddot: scalar = 0x0308
        case .mathring: scalar = 0x030A
        case .check, .widecheck: scalar = 0x030C
        case .vec: scalar = 0x20D7
        case .doubleAcute: return 0x030B
        default: throw OpenTypeDecodeFailure.unsupported("Decoration has no selected E25 accent scalar/physical role")
        }
        guard OpenTypeW25Contract.accentScalars.contains(scalar) else {
            throw ContractError.invalid("Accent interpretation differs from actual E25 selection")
        }
        return scalar
    }

    static func stretches(_ kind: DecorationKind) -> Bool {
        [.widehat,.widecheck,.widetilde,.utilde].contains(kind)
    }

    static func attachment(advance: FontDesignUnits, explicit: FontDesignUnits?) throws -> FontDesignUnits {
        guard advance.value >= 0 else { throw ContractError.invalid("Negative native accent advance") }
        return try explicit ?? FontDesignUnits(advance.value/2)
    }

    /// Above accents retain the native accent baseline until the original base
    /// exceeds the font's AccentBaseHeight. Below accents clear actual ink using
    /// UnderbarVerticalGap. All inputs/output here are drawing points.
    static func baseline(placement: DecorationPlacement, bodyTop: Double, bodyBottom: Double,
                         accentTop: Double, accentBaseHeight: Double, underGap: Double) throws -> Double {
        guard [bodyTop,bodyBottom,accentTop,accentBaseHeight,underGap].allSatisfy(\.isFinite),
              bodyTop >= bodyBottom, accentBaseHeight >= 0, underGap >= 0 else {
            throw ContractError.invalid("Invalid native accent baseline inputs")
        }
        let result = placement == .above ? max(0,bodyTop-accentBaseHeight) : bodyBottom-underGap-accentTop
        guard result.isFinite else { throw ContractError.limitExceeded("Unrepresentable native accent baseline") }
        return result
    }
}
