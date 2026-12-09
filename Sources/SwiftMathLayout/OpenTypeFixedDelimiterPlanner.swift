import SwiftMathModel
import SwiftMathFontData

/// Physical planning for a fixed-size source intent. No source parsing, cmap
/// admission, native preparation or profile activation occurs in this helper.
enum OpenTypeFixedDelimiterPlanner {
    static let revision = "W25.C.fixed-delimiter-planner.v1"

    struct Plan {
        let sizeIndex: Int
        /// Fixed source commands keep nominal text sizing across math styles.
        let renderSize: DrawingPoints
        let target: FontDesignUnits
        /// Assembly centering uses this nominal-text axis. A ready variant uses
        /// its own native baseline, not automatic-delimiter axis recentering.
        let assemblyAxis: FontDesignUnits
        let physical: OpenTypeStretchPlan
    }

    static func plan(sizeIndex: Int, nominalSize: DrawingPoints,
                     data: OpenTypeFontData, construction: OpenTypeGlyphConstruction,
                     limits: OpenTypeStretchLimits = .standard) throws -> Plan {
        guard (1...4).contains(sizeIndex), nominalSize.value > 0, nominalSize.value <= 4096 else {
            throw ContractError.invalid("Fixed delimiter requires ordinal1...4 and supported nominal size")
        }
        guard construction.key.font == data.resource,
              construction.key.mathSHA256 == data.mathSHA256,
              construction.key.direction == .vertical else {
            throw ContractError.invalid("Fixed delimiter construction differs from the actual font/MATH/direction")
        }
        // The finite pinned source size ladder; only physical selection comes
        // from STIX. Integer tenths avoid inventing a glyph-size approximation.
        let target = try target(sizeIndex:sizeIndex,unitsPerEm:data.resource.unitsPerEm)
        let axis = try data.length(.axisHeight)
        // Preserve the real scale procedure/underflow guard used by production.
        _ = try data.points(target,at:nominalSize)
        _ = try data.points(axis,at:nominalSize)
        let physical = try OpenTypeStretchPlanner.plan(construction:construction,target:target,limits:limits)
        return .init(sizeIndex:sizeIndex,renderSize:nominalSize,target:target,
                     assemblyAxis:axis,physical:physical)
    }

    static func target(sizeIndex: Int, unitsPerEm: UInt16) throws -> FontDesignUnits {
        guard (1...4).contains(sizeIndex), (16...16_384).contains(unitsPerEm) else {
            throw ContractError.invalid("Invalid fixed delimiter ordinal/em units")
        }
        return try .init(Double(unitsPerEm)*Double([12,18,24,30][sizeIndex-1])/10)
    }
}
