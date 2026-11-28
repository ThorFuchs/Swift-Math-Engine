/// The ten text-owner commands registered by KaTeX 0.19.1 text.ts.
/// This vocabulary alone does not enable text parsing or a backend profile.
public enum TextStyleCommand: String, CaseIterable, Codable, Hashable, Sendable {
    case text = "\\text"
    case roman = "\\textrm"
    case sans = "\\textsf"
    case monospace = "\\texttt"
    case normal = "\\textnormal"
    case bold = "\\textbf"
    case medium = "\\textmd"
    case italic = "\\textit"
    case upright = "\\textup"
    case emphasis = "\\emph"
}

/// Semantic options inherited by an actual text owner. Unspecified axes remain
/// nil, preserving the difference between inherited and explicitly set values.
/// This does not name or resolve a physical font.
public struct TextStyleIntent: Codable, Hashable, Sendable {
    public enum Family: String, Codable, Hashable, Sendable { case roman, sans, monospace }
    public enum Weight: String, Codable, Hashable, Sendable { case medium, bold }
    public enum Shape: String, Codable, Hashable, Sendable { case upright, italic }

    public let family: Family?
    public let weight: Weight?
    public let shape: Shape?
    public let inheritedMathFont: MathAlphabet?

    public init(family: Family? = nil, weight: Weight? = nil, shape: Shape? = nil,
                inheritedMathFont: MathAlphabet? = nil) {
        self.family = family; self.weight = weight; self.shape = shape
        self.inheritedMathFont = inheritedMathFont
    }

    /// Mirrors optionsWithFont and withTextFont* at the pinned upstream commit.
    /// A style command clears the inherited math font but changes only its
    /// own text axis; plain \\text leaves every option untouched.
    public func applying(_ command: TextStyleCommand) -> Self {
        switch command {
        case .text: return self
        case .roman, .normal: return .init(family: .roman, weight: weight, shape: shape)
        case .sans: return .init(family: .sans, weight: weight, shape: shape)
        case .monospace: return .init(family: .monospace, weight: weight, shape: shape)
        case .bold: return .init(family: family, weight: .bold, shape: shape)
        case .medium: return .init(family: family, weight: .medium, shape: shape)
        case .italic: return .init(family: family, weight: weight, shape: .italic)
        case .upright: return .init(family: family, weight: weight, shape: .upright)
        case .emphasis: return .init(family: family, weight: weight, shape: shape == .italic ? .upright : .italic)
        }
    }
}
