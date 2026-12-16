import Foundation

/// Text shaping evidence for one glyph.
package enum PreparedOpenTypeStyledText {
    package struct Glyph: Sendable {
        package let glyph: GlyphID
        package let font: FontID?
        package let x, y: Double
        package let inkX, inkY, inkWidth, inkHeight: Double
        package let nodes: [NodeID]
        package let spans: [SourceSpan]
        package init(glyph: GlyphID, x: Double, y: Double, inkX: Double, inkY: Double,
                     inkWidth: Double, inkHeight: Double, nodes: [NodeID], spans: [SourceSpan], font: FontID? = nil) {
            self.glyph = glyph; self.font = font; self.x = x; self.y = y; self.inkX = inkX; self.inkY = inkY
            self.inkWidth = inkWidth; self.inkHeight = inkHeight; self.nodes = nodes; self.spans = spans
        }
    }
}

/// A shaped text run, issued only inside the active combined owner.
package enum PreparedOpenTypeMixedText {
    package struct Run: Sendable {
        package let owner: NodeID
        package let covered: [NodeID]
        package let face: FontID
        package let glyphs: [PreparedOpenTypeStyledText.Glyph]
        package let advance: Double
        package init(owner: NodeID, covered: [NodeID], face: FontID,
                     glyphs: [PreparedOpenTypeStyledText.Glyph], advance: Double) {
            self.owner = owner; self.covered = covered; self.face = face; self.glyphs = glyphs; self.advance = advance
        }
    }
}

/// Request-bound combined preparation for the explicit shared source route.
package struct PreparedOpenTypeSharedText: Sendable {
    package let notation: ValidatedNotationDocument
    package let profile: LayoutProfile
    package let mathRequest, request: LayoutRequest
    package let token: RequestToken
    package let owner: UUID
    package let runs: [PreparedOpenTypeMixedText.Run]
    /// Installed fonts that draw text characters the text faces lack.
    package let systemFonts: [FontResource]
    package init(notation: ValidatedNotationDocument, profile: LayoutProfile, mathRequest: LayoutRequest, request: LayoutRequest,
                 token: RequestToken, owner: UUID, runs: [PreparedOpenTypeMixedText.Run], systemFonts: [FontResource] = []) {
        self.notation = notation; self.profile = profile; self.mathRequest = mathRequest; self.request = request
        self.token = token; self.owner = owner; self.runs = runs; self.systemFonts = systemFonts
    }
}
