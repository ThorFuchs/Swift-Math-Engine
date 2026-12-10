import Foundation

/// Live, source-bound text shaping evidence. Construction is restricted to
/// the package's physical owner; decoded data cannot activate this path.
package struct PreparedOpenTypeStyledText: Sendable {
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
    package let compilation: AuthenticatedTextCompilation
    package let mathRequest: LayoutRequest
    package let request: LayoutRequest
    package let token: RequestToken
    package let owner: UUID
    package let face: FontID
    package let glyphs: [Glyph]
    package let advance: Double
    package init(compilation: AuthenticatedTextCompilation, mathRequest: LayoutRequest, request: LayoutRequest,
                 token: RequestToken, owner: UUID, face: FontID, glyphs: [Glyph], advance: Double) {
        self.compilation = compilation; self.mathRequest = mathRequest; self.request = request
        self.token = token; self.owner = owner; self.face = face; self.glyphs = glyphs; self.advance = advance
    }
}

/// Finite mixed-source plan, issued only inside the active combined owner.
package struct PreparedOpenTypeMixedText: Sendable {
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
    package let compilation: AuthenticatedTextCompilation
    package let mathRequest, request: LayoutRequest
    package let token: RequestToken
    package let owner: UUID
    package let runs: [Run]
    package let expanded: Bool
    package let scope: TextOpenTypeStyledScope
    package init(compilation: AuthenticatedTextCompilation, mathRequest: LayoutRequest, request: LayoutRequest,
                 token: RequestToken, owner: UUID, runs: [Run], expanded: Bool = false, scope: TextOpenTypeStyledScope = .legacy) {
        self.compilation = compilation; self.mathRequest = mathRequest; self.request = request
        self.token = token; self.owner = owner; self.runs = runs; self.expanded = expanded; self.scope = scope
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
    package init(notation: ValidatedNotationDocument, profile: LayoutProfile, mathRequest: LayoutRequest, request: LayoutRequest,
                 token: RequestToken, owner: UUID, runs: [PreparedOpenTypeMixedText.Run]) {
        self.notation = notation; self.profile = profile; self.mathRequest = mathRequest; self.request = request
        self.token = token; self.owner = owner; self.runs = runs
    }
}
