import Foundation

/// Live, source-bound text shaping evidence. Construction is restricted to
/// the package's physical owner; decoded data cannot activate this path.
public struct PreparedOpenTypeStyledText: Sendable {
    public struct Glyph: Sendable {
        public let glyph: GlyphID
        public let font: FontID?
        public let x, y: Double
        public let inkX, inkY, inkWidth, inkHeight: Double
        public let nodes: [NodeID]
        public let spans: [SourceSpan]
        package init(glyph: GlyphID, x: Double, y: Double, inkX: Double, inkY: Double,
                     inkWidth: Double, inkHeight: Double, nodes: [NodeID], spans: [SourceSpan], font: FontID? = nil) {
            self.glyph = glyph; self.font = font; self.x = x; self.y = y; self.inkX = inkX; self.inkY = inkY
            self.inkWidth = inkWidth; self.inkHeight = inkHeight; self.nodes = nodes; self.spans = spans
        }
    }
    public let compilation: AuthenticatedTextCompilation
    public let mathRequest: LayoutRequest
    public let request: LayoutRequest
    public let token: RequestToken
    public let owner: UUID
    public let face: FontID
    public let glyphs: [Glyph]
    public let advance: Double
    package init(compilation: AuthenticatedTextCompilation, mathRequest: LayoutRequest, request: LayoutRequest,
                 token: RequestToken, owner: UUID, face: FontID, glyphs: [Glyph], advance: Double) {
        self.compilation = compilation; self.mathRequest = mathRequest; self.request = request
        self.token = token; self.owner = owner; self.face = face; self.glyphs = glyphs; self.advance = advance
    }
}

/// Finite mixed-source plan, issued only inside the active combined owner.
public struct PreparedOpenTypeMixedText: Sendable {
    public struct Run: Sendable {
        public let owner: NodeID
        public let covered: [NodeID]
        public let face: FontID
        public let glyphs: [PreparedOpenTypeStyledText.Glyph]
        public let advance: Double
        package let accentXHeight: Double?
        package init(owner: NodeID, covered: [NodeID], face: FontID,
                     glyphs: [PreparedOpenTypeStyledText.Glyph], advance: Double, accentXHeight: Double? = nil) {
            self.owner = owner; self.covered = covered; self.face = face; self.glyphs = glyphs; self.advance = advance; self.accentXHeight = accentXHeight
        }
    }
    public let compilation: AuthenticatedTextCompilation
    public let mathRequest, request: LayoutRequest
    public let token: RequestToken
    public let owner: UUID
    public let runs: [Run]
    public let expanded: Bool
    public let scope: TextOpenTypeStyledScope
    package init(compilation: AuthenticatedTextCompilation, mathRequest: LayoutRequest, request: LayoutRequest,
                 token: RequestToken, owner: UUID, runs: [Run], expanded: Bool = false, scope: TextOpenTypeStyledScope = .legacy) {
        self.compilation = compilation; self.mathRequest = mathRequest; self.request = request
        self.token = token; self.owner = owner; self.runs = runs; self.expanded = expanded; self.scope = scope
    }
}

/// Request-bound combined preparation for the explicit shared source route.
public struct PreparedOpenTypeSharedText: Sendable {
    public let compilation: AuthenticatedMacroCompilation
    public let mathRequest, request: LayoutRequest
    public let token: RequestToken
    public let owner: UUID
    public let runs: [PreparedOpenTypeMixedText.Run]
    package init(compilation: AuthenticatedMacroCompilation, mathRequest: LayoutRequest, request: LayoutRequest,
                 token: RequestToken, owner: UUID, runs: [PreparedOpenTypeMixedText.Run]) {
        self.compilation = compilation; self.mathRequest = mathRequest; self.request = request
        self.token = token; self.owner = owner; self.runs = runs
    }
}
