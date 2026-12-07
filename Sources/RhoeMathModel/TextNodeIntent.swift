/// Metadata for a future authenticated text-enabled notation selection.
/// Legacy notation validation rejects every non-nil value. These cases carry
/// semantic ownership and source identity, not physical glyphs or metrics.
public enum TextNodeIntent: Codable, Hashable, Sendable {
    /// The owning notation node's children retain their original order and IDs.
    case scope(command: TextStyleCommand, commandSpan: SourceSpan, argumentSpan: SourceSpan,
               effectiveStyle: TextStyleIntent)
    /// Token identities and real contributors for a macro-cursor text owner.
    case macroScope(command: TextStyleCommand, commandID: UInt32, openingID: UInt32, closingID: UInt32,
                    contributors: [SourceSpan], effectiveStyle: TextStyleIntent)
    /// The text-mode body of an actual color-box command.
    case macroBoxScope(command: String, commandID: UInt32, openingID: UInt32, closingID: UInt32,
                       contributors: [SourceSpan], effectiveStyle: TextStyleIntent)
    /// A text leaf retains its original source separately from logical content.
    case leaf(kind: LeafKind, authoredSpan: SourceSpan, logicalText: String)
    /// A generated token has real contributors, never a fabricated authored span.
    case generatedLeaf(kind: LeafKind, tokenID: UInt32, contributors: [SourceSpan], logicalText: String)
    /// Generated equation labels are bound to their actual display or tag command.
    case equationTagScope(contributors: [SourceSpan], effectiveStyle: TextStyleIntent)
    case equationTagLeaf(contributors: [SourceSpan], logicalText: String)
    /// A text ligature retains each actually consumed token and its contributors.
    case macroLigatureLeaf(tokenIDs: [UInt32], contributors: [SourceSpan], logicalText: String)
    /// Live macro-aware accent; both consumed tokens retain their real contributors.
    case macroAccentLeaf(command: TextAccentCommand, commandID: UInt32, baseID: UInt32, contributors: [SourceSpan], logicalText: String)
    /// Authenticated plain text group with actual brace identities.
    case macroTextGroup(openingID: UInt32, closingID: UInt32, contributors: [SourceSpan])
    /// Authenticated accent owner with its actual grouped argument and style.
    case macroAccentScope(command: TextAccentCommand, commandID: UInt32, openingID: UInt32, closingID: UInt32,
                          contributors: [SourceSpan], effectiveStyle: TextStyleIntent)
    /// Accent applied to an actual unbraced text-style command and its argument.
    case macroAccentPrimitive(command: TextAccentCommand, commandID: UInt32, baseCommandID: UInt32,
                              openingID: UInt32, closingID: UInt32, contributors: [SourceSpan], effectiveStyle: TextStyleIntent)
    /// Text accent retains its actual command, argument and original base node.
    case accent(command: TextAccentCommand, commandSpan: SourceSpan, argumentSpan: SourceSpan)
    /// The owning node has the actual embedded math subtree as its child.
    case mathTransition(delimiter: Delimiter, opening: SourceSpan, closing: SourceSpan)
    /// A live macro transition retains real delimiter token IDs and their contributors.
    case macroMathTransition(delimiter: Delimiter, openingID: UInt32, closingID: UInt32, contributors: [SourceSpan])

    public enum LeafKind: String, Codable, Hashable, Sendable { case ordinary, space, ligature }
    public enum Delimiter: String, Codable, Hashable, Sendable { case dollar, parentheses }

    public struct LeafContent: Sendable {
        public let kind: LeafKind
        public let spans: [SourceSpan]
        public let logicalText: String
    }
    package var groupedAccent: (command: TextAccentCommand, contributors: [SourceSpan], style: TextStyleIntent)? {
        switch self {
        case .macroAccentScope(let command, _, _, _, let spans, let style),
             .macroAccentPrimitive(let command, _, _, _, _, let spans, let style): (command, spans, style)
        default: nil
        }
    }
    public var isMathTransition: Bool {
        switch self { case .mathTransition, .macroMathTransition: true; default: false }
    }
    public var scopeContent: (command: TextStyleCommand, effectiveStyle: TextStyleIntent)? {
        switch self {
        case .scope(let command, _, _, let style), .macroScope(let command, _, _, _, _, let style): (command, style)
        case .macroBoxScope(_, _, _, _, _, let style), .equationTagScope(_, let style): (.text, style)
        default: nil
        }
    }
    public var leafContent: LeafContent? {
        switch self {
        case .leaf(let kind, let span, let text): .init(kind: kind, spans: [span], logicalText: text)
        case .generatedLeaf(let kind, _, let spans, let text): .init(kind: kind, spans: spans, logicalText: text)
        case .macroLigatureLeaf(_, let spans, let text), .equationTagLeaf(let spans, let text): .init(kind: .ordinary, spans: spans, logicalText: text)
        case .macroAccentLeaf(_, _, _, let spans, let text): .init(kind: .ordinary, spans: spans, logicalText: text)
        default: nil
        }
    }
}
