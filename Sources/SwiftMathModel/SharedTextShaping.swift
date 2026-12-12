import Foundation

/// The selected, verified face cannot represent the requested text.
package struct SharedTextShapingFailure: Error, Sendable {
    package let message: String
    package init(_ message: String) { self.message = message }
}

/// Backend-independent observations from one verified, request-local text face:
/// Core Text on Apple platforms, HarfBuzz and FreeType elsewhere.
package struct SharedTextShapedGlyph: Sendable {
    package let id: GlyphID
    package let utf16Index: Int
    package let x, y, advance: Double
    package let inkX, inkY, inkWidth, inkHeight: Double
    package init(id: GlyphID, utf16Index: Int, x: Double, y: Double, advance: Double,
                 inkX: Double, inkY: Double, inkWidth: Double, inkHeight: Double) {
        self.id = id; self.utf16Index = utf16Index; self.x = x; self.y = y; self.advance = advance
        self.inkX = inkX; self.inkY = inkY; self.inkWidth = inkWidth; self.inkHeight = inkHeight
    }
}
package struct SharedTextShapedRun: Sendable {
    package let face: FontResource
    package let glyphs: [SharedTextShapedGlyph]
    package let width, ascent, descent, xHeight: Double
    package init(face: FontResource, glyphs: [SharedTextShapedGlyph], width: Double, ascent: Double, descent: Double, xHeight: Double) {
        self.face = face; self.glyphs = glyphs; self.width = width; self.ascent = ascent; self.descent = descent; self.xHeight = xHeight
    }
}
