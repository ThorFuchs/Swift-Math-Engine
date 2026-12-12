import SwiftMathModel
import SwiftMathFontData

/// C-owned FontDU materialization. Source validation, owner identity and the
/// aggregate request budgets stay with the caller; no profile is activated here.
enum OpenTypeFixedDelimiterPlacement {
    struct Geometry {
        let advance, logicalBottom, logicalTop: FontDesignUnits
        let placements: [OpenTypeDelimiterGlyphPlacement]
    }

    static func materialize(_ plan: OpenTypeFixedDelimiterPlanner.Plan,
                            metrics: PreparedOpenTypeMetrics) throws -> Geometry {
        let key = plan.physical.constructionKey
        guard key.font == metrics.identity.font, key.mathSHA256 == metrics.identity.mathSHA256 else {
            throw ContractError.invalid("Fixed delimiter plan differs from prepared font/MATH")
        }
        // This route is the actual prepared construction-membership gate. It
        // cannot obtain a glyph from cmap or an unprepared physical fallback.
        let observations = try plan.physical.glyphs.map { try metrics.glyph($0.glyph,in:key) }
        return try geometry(plan.physical,axis:plan.assemblyAxis,observations:observations)
    }

    /// Internal vector seam for arithmetic controls. Supplying observations to
    /// this helper does not create PreparedOpenTypeMetrics or native evidence.
    static func geometry(_ plan: OpenTypeStretchPlan, axis: FontDesignUnits,
                         observations: [OpenTypeGlyphMeasurement]) throws -> Geometry {
        guard plan.constructionKey.direction == .vertical,
              !plan.glyphs.isEmpty, plan.glyphs.count <= OpenTypeStretchLimits.maximumParts,
              observations.count == plan.glyphs.count,
              zip(plan.glyphs,observations).allSatisfy({ pair in pair.0.glyph == pair.1.glyph }) else {
            throw ContractError.invalid("Fixed delimiter placement requires exact ordered observations")
        }
        let width = observations.map(\.advance.value).max() ?? 0
        switch plan.kind {
        case .variant:
            guard plan.glyphs.count == 1, plan.glyphs[0].offset.value == 0 else {
                throw ContractError.invalid("Fixed delimiter ready variant is not one native glyph")
            }
            let glyph = observations[0]
            let top = glyph.inkY.value + glyph.inkHeight.value
            guard top.isFinite else { throw ContractError.limitExceeded("Fixed variant ink extent overflow") }
            // A fixed ready variant keeps the font's native baseline. Its real
            // outline bounds, rather than a recentered fullAdvance, bound ink.
            return try .init(advance:FontDesignUnits(width),logicalBottom:glyph.inkY,
                logicalTop:FontDesignUnits(top),placements:[.init(measurement:glyph,x:.zero,baseline:.zero)])
        case .assembly:
            let bottom = axis.value - plan.extent.value / 2
            let top = bottom + plan.extent.value
            guard bottom.isFinite, top.isFinite, top > bottom else {
                throw ContractError.limitExceeded("Fixed delimiter assembly extent is unrepresentable")
            }
            var placements: [OpenTypeDelimiterGlyphPlacement] = []
            placements.reserveCapacity(plan.glyphs.count)
            for (part,glyph) in zip(plan.glyphs,observations) {
                let x = (width-glyph.advance.value)/2
                let baseline = bottom + part.offset.value - glyph.inkY.value
                placements.append(try .init(measurement:glyph,x:FontDesignUnits(x),baseline:FontDesignUnits(baseline)))
            }
            return try .init(advance:FontDesignUnits(width),logicalBottom:FontDesignUnits(bottom),
                logicalTop:FontDesignUnits(top),placements:placements)
        }
    }
}
