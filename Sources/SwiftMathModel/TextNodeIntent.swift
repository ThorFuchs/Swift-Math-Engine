/// Metadata for a future authenticated text-enabled notation selection.
/// Legacy notation validation rejects every non-nil value. These cases carry
/// semantic ownership and source identity, not physical glyphs or metrics.
package enum TextNodeIntent: Codable, Hashable, Sendable {
    /// The owning notation node's children retain their original order and IDs.
    case scope(command: TextStyleCommand, commandSpan: SourceSpan, argumentSpan: SourceSpan,
               effectiveStyle: TextStyleIntent)
    /// Token identities and real contributors for a macro-cursor text owner.
    case macroScope(command: TextStyleCommand, commandID: UInt32, openingID: UInt32, closingID: UInt32,
                    contributors: [SourceSpan], effectiveStyle: TextStyleIntent)
    /// A text leaf retains its original source separately from logical content.
    case leaf(kind: LeafKind, authoredSpan: SourceSpan, logicalText: String)
    /// A generated token has real contributors, never a fabricated authored span.
    case generatedLeaf(kind: LeafKind, tokenID: UInt32, contributors: [SourceSpan], logicalText: String)
    /// Text accent retains its actual command, argument and original base node.
    case accent(command: TextAccentCommand, commandSpan: SourceSpan, argumentSpan: SourceSpan)
    /// The owning node has the actual embedded math subtree as its child.
    case mathTransition(delimiter: Delimiter, opening: SourceSpan, closing: SourceSpan)

    package enum LeafKind: String, Codable, Hashable, Sendable { case ordinary, space, ligature }
    /// `implicit`: a math-only command in text, such as \kern or \raisebox,
    /// whose opening span is the command and whose closing span is empty.
    package enum Delimiter: String, Codable, Hashable, Sendable { case dollar, parentheses, implicit }

    package struct LeafContent: Sendable {
        package let kind: LeafKind
        package let spans: [SourceSpan]
        package let logicalText: String
    }
    package var scopeContent: (command: TextStyleCommand, effectiveStyle: TextStyleIntent)? {
        switch self {
        case .scope(let command, _, _, let style), .macroScope(let command, _, _, _, _, let style): (command, style)
        default: nil
        }
    }
    package var leafContent: LeafContent? {
        switch self {
        case .leaf(let kind, let span, let text): .init(kind: kind, spans: [span], logicalText: text)
        case .generatedLeaf(let kind, _, let spans, let text): .init(kind: kind, spans: spans, logicalText: text)
        default: nil
        }
    }
}
