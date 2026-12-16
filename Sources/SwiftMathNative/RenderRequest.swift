import Foundation
import SwiftMathModel
#if canImport(SwiftMathQuartz)
@_exported import SwiftMathQuartz
#else
@_exported import SwiftMathModel
#endif

/// The fonts a formula is drawn with, and the layout that goes with them.
///
/// `kaTeXFonts` uses KaTeX's own fonts and layout rules. `stixTwo` lays out
/// with the OpenType MATH table of STIX Two Math and sets text in STIX Two
/// Text; `ibmPlex` uses the same OpenType layout with IBM Plex Math and IBM
/// Plex Serif. Both OpenType fonts draw `\textsf` and `\texttt` with IBM Plex
/// Sans and Mono. Every font ships with the package and is pinned by hash.
public enum MathFont: String, Sendable {
    /// KaTeX's own layout and fonts. Its output follows KaTeX most closely.
    case kaTeXFonts
    /// OpenType MATH layout with STIX Two.
    case stixTwo
    /// OpenType MATH layout with IBM Plex.
    case ibmPlex
}
/// What a render produces.
public enum OutputFormat: Sendable {
    /// An SVG image drawn with the fonts. Glyphs are outline paths; no font
    /// is embedded or referenced.
    case svg(MathFont)
    /// A one-page PDF drawn with the fonts, which it embeds. Its
    /// background must be clear.
    case pdf(MathFont)
    /// A PNG image drawn with the fonts. `pixelsPerPoint` scales points to
    /// pixels and must be greater than 0 and at most 8.
    case png(MathFont, pixelsPerPoint: Double)
    /// Presentation MathML with its stylesheet, as `MathMLEngine` produces it.
    case presentationMathML
}

/// An sRGB color. Every component is in `0...1`; a render with another value
/// fails before any font is opened.
public struct RGBAColor: Sendable {
    /// The red component, in `0...1`.
    public let red: Double
    /// The green component, in `0...1`.
    public let green: Double
    /// The blue component, in `0...1`.
    public let blue: Double
    /// The opacity, from 0 (clear) to 1 (opaque).
    public let alpha: Double
    /// A color from its components, each in `0...1`.
    ///
    /// - Parameters:
    ///   - red: The red component.
    ///   - green: The green component.
    ///   - blue: The blue component.
    ///   - alpha: The opacity, from 0 (clear) to 1 (opaque).
    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
    }
    /// Opaque black, the default foreground.
    public static let black = Self(red: 0, green: 0, blue: 0)
    /// Fully transparent, the default background.
    public static let clear = Self(red: 0, green: 0, blue: 0, alpha: 0)
    var isValid: Bool { [red, green, blue, alpha].allSatisfy { $0.isFinite && (0...1).contains($0) } }
}

/// The STIX Two Text faces that ``MathFont/stixTwo`` sets text in.
public enum TextFace: String, Hashable, Sendable {
    /// STIX Two Text Regular.
    case regular
    /// STIX Two Text Italic.
    case italic
    /// STIX Two Text Bold.
    case bold
    /// STIX Two Text Bold Italic.
    case boldItalic
}

/// STIX Two font files the caller supplies instead of the packaged copies.
///
/// The bytes must be identical to the pinned fonts the package ships; others
/// are rejected. A face that is not supplied is not taken from the package or
/// the system, so a formula that needs it fails.
public struct MathFontData: Sendable {
    /// The bytes of `STIXTwoMath-Regular.otf`.
    public let math: Data?
    /// The bytes of the STIX Two Text faces, by face.
    public let textFaces: [TextFace: Data]
    /// Font data from the math face and any text faces.
    ///
    /// - Parameters:
    ///   - math: The bytes of `STIXTwoMath-Regular.otf`, or `nil` to supply
    ///     no math face.
    ///   - textFaces: The bytes of the STIX Two Text faces you supply, by face.
    public init(math: Data?, textFaces: [TextFace: Data] = [:]) {
        self.math = math; self.textFaces = textFaces
    }
}
/// Where ``MathFont/stixTwo`` reads its STIX Two fonts from.
public enum MathFontResources: Sendable {
    /// The fonts packaged with `SwiftMathNative`.
    case packaged
    /// Fonts the caller supplies, checked against the packaged ones.
    case supplied(MathFontData)
}

/// One formula to render with ``FormulaRenderer``: its TeX source, the output,
/// and how to draw it.
public struct RenderRequest: Sendable {
    /// The TeX source of the formula, without math delimiters.
    public let source: String
    // The engine's name and revision for the source; tests set them, callers
    // never need to.
    package let documentID: String
    package let revision: UInt64
    /// Inline or display style.
    public let mode: MathMode
    /// The format of the result and the fonts it is drawn with.
    public let output: OutputFormat
    /// The font size in points, from 1 to 512.
    public let pointSize: Double
    /// Space around the formula in points, from 0 to 1,024.
    public let padding: Double
    /// The color of glyphs and rules.
    public let foreground: RGBAColor
    /// The color behind the formula. A PDF needs a clear background.
    public let background: RGBAColor
    /// The most pixels a PNG may have, from 1 to 67,108,864. A larger image
    /// fails instead of being drawn.
    public let maxPixels: Int
    /// The limits of this render.
    public let budgets: EngineBudgets
    /// KaTeX's render options, such as `macros`, `throwOnError` and `trust`.
    public let options: RenderOptions
    package init(source: String, documentID: String = "headless", revision: UInt64 = 0,
                mode: MathMode = .inline,
                output: OutputFormat, pointSize: Double = 20, padding: Double = 2,
                foreground: RGBAColor = .black, background: RGBAColor = .clear,
                maxPixels: Int = 16_777_216, budgets: EngineBudgets = .init(), options: RenderOptions = .init()) {
        self.source = source; self.documentID = documentID; self.revision = revision
        self.mode = mode; self.output = output; self.pointSize = pointSize
        self.padding = padding; self.foreground = foreground; self.background = background
        self.maxPixels = maxPixels; self.budgets = budgets; self.options = options
    }

    /// A request for one formula. Only `tex` and `output` are required; the
    /// other values are KaTeX's defaults or drawing defaults.
    ///
    /// ```swift
    /// let request = RenderRequest(tex: #"\sqrt{2}"#, mode: .display, output: .png(.ibmPlex, pixelsPerPoint: 3))
    /// ```
    ///
    /// The renderer checks the ranges when it renders, not here.
    ///
    /// - Parameters:
    ///   - source: The TeX source of the formula, without math delimiters such as `$`.
    ///   - mode: Inline or display style.
    ///   - output: The format of the result and the fonts it is drawn with.
    ///   - pointSize: The font size in points, from 1 to 512.
    ///   - padding: Space around the formula in points, from 0 to 1,024.
    ///   - foreground: The color of glyphs and rules.
    ///   - background: The color behind the formula; a PDF needs a clear one.
    ///   - maxPixels: The most pixels a PNG may have, from 1 to 67,108,864.
    ///   - budgets: The limits of this render.
    ///   - options: KaTeX's render options, such as `macros`, `throwOnError` and `trust`.
    public init(tex source: String, mode: MathMode = .inline, output: OutputFormat,
                pointSize: Double = 20, padding: Double = 2,
                foreground: RGBAColor = .black, background: RGBAColor = .clear,
                maxPixels: Int = 16_777_216, budgets: EngineBudgets = .init(),
                options: RenderOptions = .init()) {
        self.init(source: source, mode: mode, output: output, pointSize: pointSize, padding: padding,
                  foreground: foreground, background: background, maxPixels: maxPixels, budgets: budgets,
                  options: options)
    }

    /// The public request with a source name and revision, for tests.
    package init(tex source: String, mode: MathMode = .inline, output: OutputFormat,
                 pointSize: Double = 20, padding: Double = 2,
                 foreground: RGBAColor = .black, background: RGBAColor = .clear,
                 maxPixels: Int = 16_777_216, budgets: EngineBudgets = .init(),
                 options: RenderOptions = .init(), documentID: String, revision: UInt64 = 0) {
        self.init(source: source, documentID: documentID, revision: revision, mode: mode,
                  output: output, pointSize: pointSize, padding: padding, foreground: foreground,
                  background: background, maxPixels: maxPixels, budgets: budgets, options: options)
    }

    /// The same request for another source text.
    func replacingSource(_ text: String) -> Self {
        .init(source: text, documentID: documentID, revision: revision, mode: mode, output: output,
              pointSize: pointSize, padding: padding, foreground: foreground, background: background,
              maxPixels: maxPixels, budgets: budgets, options: options)
    }
}

extension RenderFailure {
    /// The stage of a render that failed.
    public enum Stage: String, Sendable {
        /// The request's values are out of range.
        case request
        /// The TeX source was rejected.
        case source
        /// The formula could not be prepared for layout.
        case projection
        /// A font could not be opened or checked.
        case resources
        /// The formula could not be laid out.
        case layout
        /// The laid-out formula could not be drawn.
        case drawing
        /// MathML export failed.
        case mathML
        /// The result could not be encoded or written.
        case output
        /// The task running the render was cancelled.
        case cancelled
    }
}

/// Why a render failed.
public struct RenderFailure: Error, Sendable {
    /// The stage that failed.
    public let stage: Stage
    /// A short description of the failure.
    public let message: String
    /// The errors behind the failure, with their source positions.
    public let diagnostics: [Diagnostic]
    package init(_ stage: Stage, _ message: String, diagnostics: [Diagnostic] = []) {
        self.stage = stage; self.message = message; self.diagnostics = diagnostics
    }
}

extension RenderFailure: LocalizedError, CustomStringConvertible {
    /// The failure's ``message``, for `localizedDescription` and error reports.
    public var errorDescription: String? { message }
    /// The failure's ``message``.
    public var description: String { message }
}

/// The frame of a drawn formula, in points.
public struct RenderViewport: Sendable {
    /// The width of the output in points, including the padding.
    public let width: Double
    /// The height of the output in points, including the padding.
    public let height: Double
    /// The start of the formula's baseline, from the left edge.
    public let baselineX: Double
    /// The start of the formula's baseline, from the top edge, with y
    /// pointing down. Align this point with the baseline of surrounding text.
    public let baselineY: Double
    /// The width of a PNG in pixels; nil for SVG and PDF.
    public let pixelWidth: Int?
    /// The height of a PNG in pixels; nil for SVG and PDF.
    public let pixelHeight: Int?
}

/// The output of a render and what it measured.
public struct RenderResult: Sendable {
    /// The encoded output: SVG, PDF, PNG or MathML, as `mediaType` says.
    public internal(set) var data: Data
    /// Non-fatal notes; with `throwOnError` false, the errors of a formula
    /// that was drawn as its source text.
    public internal(set) var diagnostics: [Diagnostic] = []
    /// The render options' macros with the formula's global definitions
    /// (`\gdef`, `\global\def`, and with `globalGroup` every definition
    /// outside a group), as KaTeX leaves them in its macros object. Pass
    /// them as the next formula's `macros` to share definitions.
    public internal(set) var macros: [String: String] = [:]
    /// The media type of `data`: `image/svg+xml`, `application/pdf`,
    /// `image/png` or `application/mathml+xml`.
    public let mediaType: String
    /// For MathML output, the stylesheet the markup needs; nil otherwise.
    public let stylesheet: String?
    package let sourceDocument: SourceDocument
    package let sourceProfile: SourceProfile
    package let registry: RegistryIdentity
    package let compilerProducer: String
    /// The fonts the result is drawn with; nil for MathML.
    public let font: MathFont?
    package let layoutProfile: LayoutProfile?
    package let layoutProducer: DisplayProducer?
    package let rendererRevision: String?
    package let fontResources: [FontResource]
    /// The formula's size and baseline in points; nil for MathML.
    public let metrics: FormulaMetrics?
    /// The output frame; nil for MathML.
    public let viewport: RenderViewport?
    package let mathMLTarget: CoreTarget?
    package let mathMLProducer: String?
    /// Actual native layout and PDF receipt, if those stages completed. These
    /// contain no live font handles and are not reconstructed from PDF bytes.
    package let nativeLayout: LayoutResult?
    #if canImport(SwiftMathQuartz)
    /// The PDF with its frame, for PDF output on Apple platforms; show it
    /// with `RenderedFormulaView`. Nil for other outputs and on Linux.
    public let renderedFormula: RenderedFormula?
    #endif

    /// The revisions of the engine parts that produced the result. Two results
    /// of equal requests with equal revisions have equal output, so the value
    /// fits a cache key. Its format is not specified and may change in any
    /// release.
    public var revision: String {
        [compilerProducer, rendererRevision ?? "-", mathMLProducer ?? "-"].joined(separator: " ")
    }
}

