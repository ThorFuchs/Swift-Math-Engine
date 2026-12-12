import Foundation
import SwiftMathModel
#if canImport(SwiftMathQuartz)
@_exported import SwiftMathQuartz
#else
@_exported import SwiftMathModel
#endif

/// Explicit finite source routes; none claims complete KaTeX support.
public enum HeadlessMode: String, Sendable { case inline, display }
/// The native drawing backend. `openType` draws with STIX Two Math and STIX
/// Two Text; `ibmPlex` draws the same OpenType layouts with IBM Plex Math and
/// IBM Plex Serif. Both draw `\textsf` and `\texttt` with IBM Plex Sans and Mono.
public enum HeadlessBackend: String, Sendable { case kaTeXFonts, openType, ibmPlex }
public enum HeadlessOutput: Sendable {
    /// Glyph outlines as SVG paths; no font is embedded or referenced.
    case svg(HeadlessBackend)
    case pdf(HeadlessBackend)
    case png(HeadlessBackend, pixelsPerPoint: Double)
    /// The named broader Presentation MathML target, not strict MathML Core.
    case presentationMathML
}

/// Finite sRGB components. Values are checked before any native resources are opened.
public struct HeadlessColor: Sendable {
    public let red, green, blue, alpha: Double
    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
    }
    public static let black = Self(red: 0, green: 0, blue: 0)
    public static let clear = Self(red: 0, green: 0, blue: 0, alpha: 0)
    var isValid: Bool { [red, green, blue, alpha].allSatisfy { $0.isFinite && (0...1).contains($0) } }
}

/// The finite STIX text-face roles used by the selected OpenType text route.
public enum HeadlessTextFace: String, Hashable, Sendable { case regular, italic, bold, boldItalic }
/// Supplied bytes are still checked against the exact pinned identities; missing
/// data never falls back to packaged or system fonts.
public struct HeadlessOpenTypeFontData: Sendable {
    public let math: Data?
    public let textFaces: [HeadlessTextFace: Data]
    public init(math: Data?, textFaces: [HeadlessTextFace: Data] = [:]) {
        self.math = math; self.textFaces = textFaces
    }
}
public enum HeadlessOpenTypeResources: Sendable {
    case packaged
    case supplied(HeadlessOpenTypeFontData)
}

public typealias HeadlessBudgets = EngineBudgets

/// Immutable request on the one grammar (ADR 0001).
public struct HeadlessRequest: Sendable {
    public let source: String
    public let documentID: String
    public let revision: UInt64
    public let mode: HeadlessMode
    public let output: HeadlessOutput
    public let pointSize: Double
    public let padding: Double
    public let foreground: HeadlessColor
    public let background: HeadlessColor
    public let maxPixels: Int
    public let budgets: HeadlessBudgets
    /// KaTeX's render options: macros, `throwOnError` and `errorColor`, and
    /// for MathML output `provenance`.
    public let options: RenderOptions
    package init(source: String, documentID: String = "headless", revision: UInt64 = 0,
                mode: HeadlessMode = .inline,
                output: HeadlessOutput, pointSize: Double = 20, padding: Double = 2,
                foreground: HeadlessColor = .black, background: HeadlessColor = .clear,
                maxPixels: Int = 16_777_216, budgets: HeadlessBudgets = .init(), options: RenderOptions = .init()) {
        self.source = source; self.documentID = documentID; self.revision = revision
        self.mode = mode; self.output = output; self.pointSize = pointSize
        self.padding = padding; self.foreground = foreground; self.background = background
        self.maxPixels = maxPixels; self.budgets = budgets; self.options = options
    }

    /// A request on the single public source profile.
    public init(tex source: String, mode: HeadlessMode = .inline, output: HeadlessOutput,
                pointSize: Double = 20, padding: Double = 2,
                foreground: HeadlessColor = .black, background: HeadlessColor = .clear,
                maxPixels: Int = 16_777_216, budgets: HeadlessBudgets = .init(),
                options: RenderOptions = .init(),
                documentID: String = "headless", revision: UInt64 = 0) {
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

public enum HeadlessStage: String, Sendable { case request, source, projection, resources, layout, drawing, mathML, output, cancelled }
public struct HeadlessFailure: Error, Sendable {
    public let stage: HeadlessStage
    public let message: String
    public let diagnostics: [Diagnostic]
    package init(_ stage: HeadlessStage, _ message: String, diagnostics: [Diagnostic] = []) {
        self.stage = stage; self.message = message; self.diagnostics = diagnostics
    }
}

public struct HeadlessViewport: Sendable {
    public let width, height, baselineX, baselineY: Double
    public let pixelWidth, pixelHeight: Int?
}
public struct HeadlessResult: Sendable {
    public internal(set) var data: Data
    /// Non-fatal notes; with `throwOnError` false, the errors of a formula
    /// that was drawn as its source text.
    public internal(set) var diagnostics: [Diagnostic] = []
    /// The render options' macros with the formula's global definitions
    /// (`\gdef`, `\global\def`, and with `globalGroup` every definition
    /// outside a group), as KaTeX leaves them in its macros object. Pass
    /// them as the next formula's `macros` to share definitions.
    public internal(set) var macros: [String: String] = [:]
    public let mediaType: String
    public let stylesheet: String?
    package let sourceDocument: SourceDocument
    package let sourceProfile: SourceProfile
    package let registry: RegistryIdentity
    public let compilerProducer: String
    public let backend: HeadlessBackend?
    package let layoutProfile: LayoutProfile?
    package let layoutProducer: DisplayProducer?
    public let rendererRevision: String?
    package let fontResources: [FontResource]
    public let metrics: FormulaMetrics?
    public let viewport: HeadlessViewport?
    package let mathMLTarget: CoreTarget?
    public let mathMLProducer: String?
    /// Actual native layout and PDF receipt, if those stages completed. These
    /// contain no live font handles and are not reconstructed from PDF bytes.
    package let nativeLayout: LayoutResult?
    #if canImport(SwiftMathQuartz)
    public let nativePDF: QuartzPDFArtifact?
    #endif
}

