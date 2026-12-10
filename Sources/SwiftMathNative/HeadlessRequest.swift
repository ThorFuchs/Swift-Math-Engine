import Foundation
import SwiftMathModel
@_exported import SwiftMathQuartz

/// Explicit finite source routes; none claims complete KaTeX support.
package enum HeadlessInput: String, Sendable {
    /// The single public profile: `math` first, then `macroLatest` when the
    /// standard grammar rejects the source.
    case latest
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
    /// The evolving grammar (F2): what sharedV15 accepts, plus every surface
    /// added since. It replaces sharedV15 in `latest`.
    case macroLatest
    /// V4 inline text adds a finite set of Unicode witnesses. Its native
    /// selection currently supports OpenType; KaTeX-font drawing is unavailable.
    case mixedTextUnicode
    /// Separate V4 selection for ordinary ruled fractions and empty text.
    case mixedTextUnicodeComposition
}
extension HeadlessInput {
    /// The routes behind `latest`, in the order they are tried. The mixed-text
    /// routes are inline only.
    static func latestOrder(_ mode: HeadlessMode) -> [HeadlessInput] {
        let routes: [HeadlessInput] = [.math, .macroLatest, .sharedV14, .sharedV13, .sharedV12, .sharedV11, .sharedV10,
            .sharedV9, .sharedV8, .sharedV7, .sharedV6, .sharedV5, .sharedV4, .sharedV3, .sharedV2, .sharedV1,
            .macroBuiltinsV1, .macroDefinitionsV2, .macroDefinitionsV1, .macroStructuresV2]
        let text: [HeadlessInput] = [.mixedTextUnicodeComposition, .mixedTextUnicode, .mixedText]
        return mode == .inline ? routes + text : routes
    }
    /// The routes whose source diagnostics a total rejection reports.
    static let latestReported: Set<HeadlessInput> = [.math, .macroLatest, .mixedTextUnicodeComposition]
}

public enum HeadlessMode: String, Sendable { case inline, display }
/// The native drawing backend. `openType` draws with STIX Two Math and STIX
/// Two Text; `ibmPlex` draws the same OpenType layouts with IBM Plex Math and
/// IBM Plex Serif. Both draw `\textsf` and `\texttt` with IBM Plex Sans and Mono.
public enum HeadlessBackend: String, Sendable { case kaTeXFonts, openType, ibmPlex }
/// Selects a finite OpenType math capability without changing the source route.
/// The established selection preserves the original W24 behavior; structural
/// uses the later W26 resource and layout contract; full RC1 and visual
/// qualification remain open.
package enum HeadlessOpenTypeMathSelection: String, Sendable {
    case established
    case structural
    /// Explicit experimental brace-label layout; no historical profile changes.
    case braceLabels
}
public enum HeadlessOutput: Sendable {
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

/// Immutable request. Mixed text currently selects the explicit inline V3 source profile.
public struct HeadlessRequest: Sendable {
    public let source: String
    public let documentID: String
    public let revision: UInt64
    package let input: HeadlessInput
    public let mode: HeadlessMode
    public let output: HeadlessOutput
    public let pointSize: Double
    public let padding: Double
    public let foreground: HeadlessColor
    public let background: HeadlessColor
    public let maxPixels: Int
    public let budgets: HeadlessBudgets
    package let openTypeMathSelection: HeadlessOpenTypeMathSelection
    package init(source: String, documentID: String = "headless", revision: UInt64 = 0,
                input: HeadlessInput = .math, mode: HeadlessMode = .inline,
                output: HeadlessOutput, pointSize: Double = 20, padding: Double = 2,
                foreground: HeadlessColor = .black, background: HeadlessColor = .clear,
                maxPixels: Int = 16_777_216, budgets: HeadlessBudgets = .init(),
                openTypeMathSelection: HeadlessOpenTypeMathSelection = .established) {
        self.source = source; self.documentID = documentID; self.revision = revision
        self.input = input; self.mode = mode; self.output = output; self.pointSize = pointSize
        self.padding = padding; self.foreground = foreground; self.background = background
        self.maxPixels = maxPixels; self.budgets = budgets; self.openTypeMathSelection = openTypeMathSelection
    }

    /// A request on the single public source profile.
    public init(tex source: String, mode: HeadlessMode = .inline, output: HeadlessOutput,
                pointSize: Double = 20, padding: Double = 2,
                foreground: HeadlessColor = .black, background: HeadlessColor = .clear,
                maxPixels: Int = 16_777_216, budgets: HeadlessBudgets = .init(),
                documentID: String = "headless", revision: UInt64 = 0) {
        self.init(source: source, documentID: documentID, revision: revision, input: .latest, mode: mode,
                  output: output, pointSize: pointSize, padding: padding, foreground: foreground,
                  background: background, maxPixels: maxPixels, budgets: budgets)
    }

    /// The same request on another internal source route.
    func selecting(_ input: HeadlessInput, openTypeMathSelection: HeadlessOpenTypeMathSelection? = nil) -> HeadlessRequest {
        HeadlessRequest(source: source, documentID: documentID, revision: revision, input: input, mode: mode,
                        output: output, pointSize: pointSize, padding: padding, foreground: foreground,
                        background: background, maxPixels: maxPixels, budgets: budgets,
                        openTypeMathSelection: openTypeMathSelection ?? self.openTypeMathSelection)
    }
}

public enum HeadlessStage: String, Sendable { case request, source, projection, resources, layout, drawing, mathML, output, cancelled }
public struct HeadlessFailure: Error, Sendable {
    public let stage: HeadlessStage
    public let message: String
    public let diagnostics: [Diagnostic]
    init(_ stage: HeadlessStage, _ message: String, diagnostics: [Diagnostic] = []) {
        self.stage = stage; self.message = message; self.diagnostics = diagnostics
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
    public let nativePDF: QuartzPDFArtifact?
}

/// One successful shared-source execution. The compilation is live authority;
/// its inspection is data and decoding that data does not recreate authority.
/// A failed operation throws its real `HeadlessFailure` instead of this value.
package struct SharedEngineExecution: Sendable {
    package let compilation: AuthenticatedMacroCompilation
    package let result: HeadlessResult
    package init(compilation: AuthenticatedMacroCompilation, result: HeadlessResult) {
        self.compilation = compilation
        self.result = result
    }
}
