/// Explicit, finite OpenType text projection. The token is issued only inside
/// the package from an authenticated compiler result; a decoded inspection is
/// not an authority to create one. No physical font data is carried here.
package struct TextOpenTypeProjection: Sendable {
    package struct Atom: Sendable, Equatable {
        package let nodeID: NodeID
        package let scalars: [UInt32]
        package let atomClass: AtomClass
        package let variant: MathVariant
        package init(nodeID: NodeID, scalars: [UInt32], atomClass: AtomClass, variant: MathVariant) {
            self.nodeID = nodeID; self.scalars = scalars; self.atomClass = atomClass; self.variant = variant
        }
    }
    package static let revision = "E26.B.OpenType.text-projection.v1"
    package var producerRevision: String { compilation.request.selection == .inlineTextV2
        ? "E26.B.OpenType.unicode-text-projection.v2" : Self.revision }
    package let compilation: AuthenticatedTextCompilation
    package let atoms: [Atom]
    package init(compilation: AuthenticatedTextCompilation, atoms: [Atom]) {
        self.compilation = compilation; self.atoms = atoms
    }
}

/// This is a finite policy, not a claim that the font contains every selected
/// scalar. Physical lookup must still report an absent glyph independently.
package enum TextOpenTypeResourcePolicy {
    package static let revision = "E26.STIXTwoMath.text-resource.v1"
    package static let fontSHA256 = OpenTypeMathContract.fontSHA256
    package static let mathSHA256 = OpenTypeMathContract.mathSHA256
    package static let textScalars: Set<UInt32> = Set(0x21...0x7e).union([0xa0])
}

/// A new finite physical resource envelope. The old ASCII envelope and its
/// producer remain unchanged; membership does not establish glyph coverage.
package enum TextOpenTypeUnicodeResourcePolicy {
    package static let revision = "E26.STIXTwoMath.unicode-text-resource.v2"
    package static let textScalars = TextOpenTypeResourcePolicy.textScalars.union([0x00a3])
}

package protocol TextOpenTypeLayingOut {
    func layoutTextOpenType(_ projection: TextOpenTypeProjection, request: LayoutRequest) throws -> NativeOutcome
}

/// An explicit additive projection selection; the earlier styled route stays frozen.
package enum TextOpenTypeStyledScope: String, Sendable {
    case legacy
    case ruledFractionsAndEmptyV1
    case expandedRuledFractionsAndEmptyV1
}

/// Live semantic candidate for styled OpenType text. Text leaves retain their
/// own logical scalars and inherited style; no glyph, font, shaping, or native
/// output is implied by this non-Codable value.
package struct TextOpenTypeStyledProjection: Sendable {
    package struct Atom: Sendable, Equatable {
        package let nodeID: NodeID
        package let scalars: [UInt32]
        package let atomClass: AtomClass
        package let variant: MathVariant
        package let textStyle: TextStyleIntent?
        package init(nodeID: NodeID, scalars: [UInt32], atomClass: AtomClass,
                     variant: MathVariant, textStyle: TextStyleIntent?) {
            self.nodeID = nodeID; self.scalars = scalars; self.atomClass = atomClass
            self.variant = variant; self.textStyle = textStyle
        }
    }
    package static let revision = "E26.B.OpenType.styled-text-projection.v1"
    package let compilation: AuthenticatedTextCompilation
    package let atoms: [Atom]
    package let scope: TextOpenTypeStyledScope
    package init(compilation: AuthenticatedTextCompilation, atoms: [Atom], scope: TextOpenTypeStyledScope = .legacy) {
        self.compilation = compilation; self.atoms = atoms; self.scope = scope
    }
}

/// Live projection for the bounded shared macro-and-authored-text selection.
/// Only package code can issue it; it never grants authority to decoded data.
package struct SharedOpenTypeTextProjection: Sendable {
    package static let revision = "RC1.S2.B.opentype.shared-text.v1"
    package let notation: ValidatedNotationDocument
    package let profile: LayoutProfile
    package let atoms: [TextOpenTypeStyledProjection.Atom]
    package let delimiters: [OpenTypeSemanticDelimiter]
    package init(notation: ValidatedNotationDocument, profile: LayoutProfile,
                 atoms: [TextOpenTypeStyledProjection.Atom], delimiters: [OpenTypeSemanticDelimiter] = []) {
        self.notation = notation; self.profile = profile; self.atoms = atoms; self.delimiters = delimiters
    }
}
