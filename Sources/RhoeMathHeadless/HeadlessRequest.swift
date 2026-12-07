import Foundation
import RhoeMathModel
import RhoeMathQuartz

/// Explicit finite source routes; none claims complete KaTeX support.
public enum HeadlessInput: String, Sendable {
    case math, mixedText
    /// Explicit finite user-macro structure selection; the default math route is unchanged.
    case macroStructuresV2
    case macroDefinitionsV1
    case macroDefinitionsV2
    case macroBuiltinsV1
    /// Bounded shared macro, brace, centered-dots and authored text source.
    case sharedV1
    /// Explicit structural successor; v1 remains frozen.
    case sharedV2
    case sharedV3
    case sharedV4
    case sharedV5
    case sharedV6
    case sharedV7
    case sharedV8
    case sharedV9
    case sharedV10
    case sharedV11
    case sharedV12
    case sharedV13
    case sharedV15
    case sharedV14
    /// V4 inline text adds a finite set of Unicode witnesses. Its native
    /// selection currently supports OpenType; KaTeX-font drawing is unavailable.
    case mixedTextUnicode
    /// Separate V4 selection for ordinary ruled fractions and empty text.
    case mixedTextUnicodeComposition
}
public enum HeadlessMode: String, Sendable { case inline, display }
public enum HeadlessBackend: String, Sendable { case kaTeXFonts, openType }
/// Selects a finite OpenType math capability without changing the source route.
/// The established selection preserves the original W24 behavior; structural
/// uses the later W26 resource and layout contract; full RC1 and visual
/// qualification remain open.
public enum HeadlessOpenTypeMathSelection: String, Sendable {
    case established
    case structural
    /// Explicit experimental brace-label layout; no historical profile changes.
    case braceLabels
}
public enum HeadlessOutput: Sendable {
    case pdf(HeadlessBackend)
    case png(HeadlessBackend, pixelsPerPoint: Double)
    case svg(HeadlessBackend)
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

/// Immutable request. Mixed text currently selects the explicit inline V3 source profile.
public struct HeadlessRequest: Sendable {
    public let source: String
    public let documentID: String
    public let revision: UInt64
    public let input: HeadlessInput
    public let mode: HeadlessMode
    public let output: HeadlessOutput
    public let pointSize: Double
    public let padding: Double
    public let foreground: HeadlessColor
    public let background: HeadlessColor
    public let maxPixels: Int
    public let budgets: HeadlessBudgets
    public let openTypeMathSelection: HeadlessOpenTypeMathSelection
    public let equationWidth: Double?
    public init(source: String, documentID: String = "headless", revision: UInt64 = 0,
                input: HeadlessInput = .math, mode: HeadlessMode = .inline,
                output: HeadlessOutput, pointSize: Double = 20, padding: Double = 2,
                foreground: HeadlessColor = .black, background: HeadlessColor = .clear,
                maxPixels: Int = 16_777_216, budgets: HeadlessBudgets = .init(),
                openTypeMathSelection: HeadlessOpenTypeMathSelection = .established,
                equationWidth: Double? = nil) {
        self.source = source; self.documentID = documentID; self.revision = revision
        self.input = input; self.mode = mode; self.output = output; self.pointSize = pointSize
        self.padding = padding; self.foreground = foreground; self.background = background
        self.maxPixels = maxPixels; self.budgets = budgets; self.openTypeMathSelection = openTypeMathSelection
        self.equationWidth = equationWidth
    }
}

public enum HeadlessStage: String, Sendable { case request, source, projection, resources, layout, drawing, mathML, output, cancelled }
public struct HeadlessFailure: Error, Sendable {
    public let stage: HeadlessStage
    public let message: String
    public let diagnostics: [Diagnostic]
    public let code: Diagnostic.Code?
    init(_ stage: HeadlessStage, _ message: String, diagnostics: [Diagnostic] = [], code: Diagnostic.Code? = nil) {
        self.stage = stage; self.message = message; self.diagnostics = diagnostics; self.code = code
    }
}

public struct HeadlessViewport: Sendable {
    public let width, height, baselineX, baselineY: Double
    public let pixelWidth, pixelHeight: Int?
}
public struct HeadlessResult: Sendable {
    public let data: Data
    public let mediaType: String
    public let stylesheet: String?
    public let sourceDocument: SourceDocument
    public let sourceProfile: SourceProfile
    public let registry: RegistryIdentity
    public let compilerProducer: String
    public let backend: HeadlessBackend?
    public let layoutProfile: LayoutProfile?
    public let layoutProducer: DisplayProducer?
    public let rendererRevision: String?
    public let fontResources: [FontResource]
    public let metrics: FormulaMetrics?
    public let viewport: HeadlessViewport?
    public let mathMLTarget: CoreTarget?
    public let mathMLProducer: String?
    /// Actual native layout and PDF receipt, if those stages completed. These
    /// contain no live font handles and are not reconstructed from PDF bytes.
    public let nativeLayout: LayoutResult?
    public let nativePDF: QuartzPDFArtifact?
}

/// One successful shared-source execution. The compilation is live authority;
/// its inspection is data and decoding that data does not recreate authority.
/// A failed operation throws its real `HeadlessFailure` instead of this value.
public struct SharedEngineExecution: Sendable {
    public let compilation: AuthenticatedMacroCompilation
    public let result: HeadlessResult
    package init(compilation: AuthenticatedMacroCompilation, result: HeadlessResult) {
        self.compilation = compilation
        self.result = result
    }
}
