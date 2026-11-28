/// Explicit, finite OpenType text projection. The token is issued only inside
/// the package from an authenticated compiler result; a decoded inspection is
/// not an authority to create one. No physical font data is carried here.
public struct TextOpenTypeProjection: Sendable {
    public struct Atom: Sendable, Equatable {
        public let nodeID: NodeID
        public let scalars: [UInt32]
        public let atomClass: AtomClass
        public let variant: MathVariant
        package init(nodeID: NodeID, scalars: [UInt32], atomClass: AtomClass, variant: MathVariant) {
            self.nodeID = nodeID; self.scalars = scalars; self.atomClass = atomClass; self.variant = variant
        }
    }
    public static let revision = "E26.B.OpenType.text-projection.v1"
    public var producerRevision: String { compilation.request.selection == .inlineTextV2
        ? "E26.B.OpenType.unicode-text-projection.v2" : Self.revision }
    public let compilation: AuthenticatedTextCompilation
    public let atoms: [Atom]
    package init(compilation: AuthenticatedTextCompilation, atoms: [Atom]) {
        self.compilation = compilation; self.atoms = atoms
    }
}

/// This is a finite policy, not a claim that the font contains every selected
/// scalar. Physical lookup must still report an absent glyph independently.
public enum TextOpenTypeResourcePolicy {
    public static let revision = "E26.STIXTwoMath.text-resource.v1"
    public static let projectionRevision = TextOpenTypeProjection.revision
    public static let fontSHA256 = OpenTypeMathContract.fontSHA256
    public static let mathSHA256 = OpenTypeMathContract.mathSHA256
    public static let textScalars: Set<UInt32> = Set(0x21...0x7e).union([0xa0])
}

/// A new finite physical resource envelope. The old ASCII envelope and its
/// producer remain unchanged; membership does not establish glyph coverage.
public enum TextOpenTypeUnicodeResourcePolicy {
    public static let revision = "E26.STIXTwoMath.unicode-text-resource.v2"
    public static let textScalars = TextOpenTypeResourcePolicy.textScalars.union([0x00a3])
}

public protocol TextOpenTypeLayingOut {
    func layoutTextOpenType(_ projection: TextOpenTypeProjection, request: LayoutRequest) throws -> NativeOutcome
}

/// An explicit additive projection selection; the earlier styled route stays frozen.
public enum TextOpenTypeStyledScope: String, Sendable {
    case legacy
    case ruledFractionsAndEmptyV1
    case expandedRuledFractionsAndEmptyV1
}

/// Live semantic candidate for styled OpenType text. Text leaves retain their
/// own logical scalars and inherited style; no glyph, font, shaping, or native
/// output is implied by this non-Codable value.
public struct TextOpenTypeStyledProjection: Sendable {
    public struct Atom: Sendable, Equatable {
        public let nodeID: NodeID
        public let scalars: [UInt32]
        public let atomClass: AtomClass
        public let variant: MathVariant
        public let textStyle: TextStyleIntent?
        package init(nodeID: NodeID, scalars: [UInt32], atomClass: AtomClass,
                     variant: MathVariant, textStyle: TextStyleIntent?) {
            self.nodeID = nodeID; self.scalars = scalars; self.atomClass = atomClass
            self.variant = variant; self.textStyle = textStyle
        }
    }
    public static let revision = "E26.B.OpenType.styled-text-projection.v1"
    public let compilation: AuthenticatedTextCompilation
    public let atoms: [Atom]
    public let scope: TextOpenTypeStyledScope
    package init(compilation: AuthenticatedTextCompilation, atoms: [Atom], scope: TextOpenTypeStyledScope = .legacy) {
        self.compilation = compilation; self.atoms = atoms; self.scope = scope
    }
}

/// Live projection for the bounded shared macro-and-authored-text selection.
/// Only package code can issue it; it never grants authority to decoded data.
public struct SharedOpenTypeTextProjection: Sendable {
    public static let revision = "RC1.S2.B.opentype.shared-text.v1"
    public let compilation: AuthenticatedMacroCompilation
    public let atoms: [TextOpenTypeStyledProjection.Atom]
    public let delimiters: [OpenTypeSemanticDelimiter]
    package init(compilation: AuthenticatedMacroCompilation, atoms: [TextOpenTypeStyledProjection.Atom], delimiters: [OpenTypeSemanticDelimiter] = []) {
        self.compilation = compilation; self.atoms = atoms; self.delimiters = delimiters
    }
}
