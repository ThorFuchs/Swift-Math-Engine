/// A Typst font setup that matches one of the engine's fonts: text, headings,
/// code and math from families that belong together.
///
/// The preamble is a few `#set` and `#show` rules for the start of a Typst
/// document. The fonts are not part of Typst except New Computer Modern and
/// DejaVu Sans Mono; the document's host has to provide the others, all under
/// the SIL Open Font License.
///
/// ```swift
/// let body = try TypstMathEngine().render(#"e^{i\pi} = -1"#, mode: .display).markup
/// let source = TypstFontPreset.ibmPlex.preamble + "\n" + body
/// ```
public enum TypstFontPreset: String, CaseIterable, Hashable, Sendable {
    /// IBM Plex Serif text, Plex Sans headings, Plex Mono code and IBM Plex Math.
    /// Plex Math is drawn in the serif style, so it matches Plex Serif.
    case ibmPlex
    /// STIX Two Text, Source Sans 3 headings, Source Code Pro code and STIX Two Math.
    case stix
    /// New Computer Modern with New Computer Modern Math, the Computer Modern
    /// design of KaTeX's own fonts, and DejaVu Sans Mono. All are built into Typst.
    case computerModern

    /// The font families: text, headings, code and math.
    public var families: (text: String, headings: String, code: String, math: String) {
        switch self {
        case .ibmPlex: ("IBM Plex Serif", "IBM Plex Sans", "IBM Plex Mono", "IBM Plex Math")
        case .stix: ("STIX Two Text", "Source Sans 3", "Source Code Pro", "STIX Two Math")
        case .computerModern: ("New Computer Modern", "New Computer Modern", "DejaVu Sans Mono", "New Computer Modern Math")
        }
    }

    /// Whether Typst 0.15.1 has every font of the preset built in.
    public var isBuiltIntoTypst: Bool { self == .computerModern }

    /// The `#set` and `#show` rules that select the preset's fonts.
    public var preamble: String {
        let f = families
        return """
        #set text(font: "\(f.text)")
        #show heading: set text(font: "\(f.headings)")
        #show raw: set text(font: "\(f.code)")
        #show math.equation: set text(font: "\(f.math)")
        """
    }
}
