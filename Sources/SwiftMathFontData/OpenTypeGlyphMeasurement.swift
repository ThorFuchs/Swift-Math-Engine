import SwiftMathModel

/// Native outline observation normalized once into this exact font's design units.
/// This is not a shaped advance or a declaration that a glyph has MATH layout.
package struct OpenTypeGlyphMeasurement: Encodable, Sendable {
    package let glyph: GlyphID
    package let advance: FontDesignUnits
    package let inkX, inkY, inkWidth, inkHeight: FontDesignUnits

    package init(glyph: GlyphID, advance: FontDesignUnits, inkX: FontDesignUnits,
                 inkY: FontDesignUnits, inkWidth: FontDesignUnits, inkHeight: FontDesignUnits) throws {
        guard glyph.rawValue > 0, advance.value >= 0, inkWidth.value >= 0, inkHeight.value >= 0 else {
            throw ContractError.invalid("Invalid native OpenType glyph observation")
        }
        self.glyph = glyph; self.advance = advance; self.inkX = inkX; self.inkY = inkY
        self.inkWidth = inkWidth; self.inkHeight = inkHeight
    }
}
