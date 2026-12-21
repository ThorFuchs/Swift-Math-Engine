import Foundation
@_exported import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

/// What an ODF export does when part of a formula has no exact form.
public enum ODFExportPolicy: Hashable, Sendable {
    /// Every approximation fails the render with ``FormulaFailure``, so that
    /// the caller can fall back to an image of the formula.
    case strict
    /// Approximations are exported and listed in ``ODFDocument/diagnostics``.
    case approximate
}

/// One formula for an OpenDocument file (ODF 1.4), ready to embed.
///
/// ``math`` is a MathML `math` element that holds the formula three times:
/// as MathML 3 for every reader, as StarMath 5.0, which LibreOffice reads in
/// place of the MathML, and as the TeX source. It declares the MathML
/// namespace itself, so it is at home both as the root of a formula object's
/// `content.xml` (``contentXML``) and inside a `draw:object` of a flat
/// document.
public struct ODFDocument: Hashable, Sendable {
    /// How closely the formula follows KaTeX.
    public enum Fidelity: String, Hashable, Sendable {
        /// The same structure, characters, scripts, limits, fences, alphabets
        /// and colors as KaTeX in both MathML and StarMath; spacing and glyphs
        /// come from the office application and the document's math font.
        case exact
        /// Readable and mathematically the same, but visibly different in
        /// places that ``ODFDocument/diagnostics`` lists.
        case approximate
    }
    /// The `math` element with MathML, the StarMath annotation and the TeX annotation.
    public let math: String
    /// The MathML 3 presentation markup inside ``math``, without the annotations.
    public let mathML: String
    /// The StarMath 5.0 text of the formula, as LibreOffice Math edits it.
    public let starMath: String
    /// Inline or display style, as the formula was rendered.
    public let mode: MathMode
    /// The equation number KaTeX would show, such as `(3)` for `\tag{3}`.
    /// It is not part of the formula; the document places it.
    public let tag: String?
    /// How closely the formula follows KaTeX.
    public let fidelity: Fidelity
    /// One note for each approximation, with its source span, and the notes of
    /// a formula rendered as its source text. An approximation has the code
    /// ``Diagnostic/Code/fidelityLoss``, the component
    /// ``Diagnostic/Component/notation`` and a feature ID that starts with
    /// `odf.`.
    public let diagnostics: [Diagnostic]
    /// The render options' macros with the formula's global definitions, to
    /// pass as the next formula's `macros`.
    public let macros: [String: String]
    /// The target of a trusted `\href` or `\url` around the whole formula,
    /// when the render asked for links. A document links the frame of the
    /// formula object with a `draw:a` around it.
    public let linkTarget: String?

    /// The `content.xml` of a formula object (`Object 1/content.xml` in the
    /// package): an XML declaration and ``math``.
    public var contentXML: String { "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" + math + "\n" }

    /// The media type of a formula object in the package's `manifest.xml`.
    public static let mediaType = "application/vnd.oasis.opendocument.formula"
    /// The MathML namespace, bound to the `math` prefix in ODF documents.
    public static let namespace = "http://www.w3.org/1998/Math/MathML"
}

/// Converts TeX to formulas for OpenDocument files (ODF 1.4), as KaTeX 0.19.1
/// reads it, on every platform. LibreOffice opens the result as editable
/// formulas; other readers take the MathML.
///
/// ```swift
/// let document = try ODFEngine().render(#"\frac{a}{b}"#, mode: .display)
/// let objectContent = document.contentXML   // Object 1/content.xml
/// ```
///
/// The output is deterministic and never contains markup from the source:
/// the source's text only reaches it as escaped character data.
///
/// The engine holds no state between calls and can be used from any thread.
public struct ODFEngine: Sendable {
    /// An engine. Creating one is cheap: the parser is shared by all engines of a process.
    public init() {}

    private struct Pipeline: Sendable {
        let registry: RegistrySnapshot
        let compiler: TeXCompiler
    }
    private static let pipeline = Result { () throws -> Pipeline in
        let registry = try RegistrySnapshot.everydaySourceShared()
        return Pipeline(registry: registry, compiler: TeXCompiler(registry: registry))
    }

    /// Renders one formula.
    ///
    /// - Parameters:
    ///   - tex: The TeX source, without math delimiters such as `$`.
    ///   - mode: Inline or display style.
    ///   - options: KaTeX's render options.
    ///   - budgets: Limits on the work of this render.
    ///   - policy: Whether approximations are exported or fail the render.
    ///   - links: Whether a trusted `\href` or `\url` around the whole formula
    ///     is returned as ``ODFDocument/linkTarget``. Off by default: the
    ///     content is exported and the target dropped.
    /// - Returns: The formula, its fidelity and any notes.
    /// - Throws: ``FormulaFailure`` when the options are invalid, when the
    ///   source is rejected and `options.throwOnError` is true, or when the
    ///   policy is strict and the formula has no exact form.
    public func render(_ tex: String, mode: MathMode = .inline, options: RenderOptions = .init(),
                       budgets: EngineBudgets = .init(), policy: ODFExportPolicy = .approximate,
                       links: Bool = false) throws -> ODFDocument {
        let pipeline: Pipeline
        do {
            try budgets.validate()
            try options.validate()
            pipeline = try Self.pipeline.get()
        } catch {
            throw FormulaFailure(.request, ContractError.message(for: error))
        }
        let request: CompileRequest
        do {
            let source = SourceDocument(key: .init(documentID: "odf", revision: 0), text: tex, profile: .katex0191)
            request = try CompileRequest(sources: .init(primary: source), registry: pipeline.registry.identity, mode: mode,
                                         budgets: budgets, options: options)
        } catch {
            throw FormulaFailure(.request, ContractError.message(for: error))
        }
        let outcome: CompileOutcome
        do { outcome = try pipeline.compiler.compile(request) } catch {
            throw FormulaFailure(.source, ContractError.message(for: error))
        }
        switch outcome {
        case .compiled(let notation):
            let export = ODFExporter(notation, links: links).export()
            if policy == .strict && export.level != .exact || export.level == .impossible {
                throw FormulaFailure(.export, "The formula has no exact ODF form", diagnostics: export.diagnostics)
            }
            let macros = options.macros(adding: TeXExpansionStage.globalDefinitions(tex, options: options, budgets: budgets))
            return Self.document(export.formula, tex: tex, mode: mode, tag: export.tag,
                                 fidelity: export.level == .exact ? .exact : .approximate,
                                 diagnostics: export.diagnostics, macros: macros, linkTarget: export.linkTarget)
        case .rejected(let diagnostics):
            guard !options.throwOnError else { throw FormulaFailure(.source, "Source compilation failed", diagnostics: diagnostics) }
            if policy == .strict { throw FormulaFailure(.source, "Source compilation failed", diagnostics: diagnostics) }
            // KaTeX shows a rejected formula as its source in the error color.
            let hex = RenderOptions.hexColor(options.errorColor) ?? "#cc0000"
            let color = Self.color(hex) ?? ODFColor(red: 0xCC, green: 0, blue: 0)
            return Self.document(.color(.text(tex, ODFTextStyle()), color), tex: tex, mode: mode, tag: nil,
                                 fidelity: .approximate, diagnostics: diagnostics, macros: options.macros, linkTarget: nil)
        case .notRun:
            throw FormulaFailure(.source, "Source compilation failed")
        }
    }

    private static func color(_ hex: String) -> ODFColor? {
        let digits = Array(hex.dropFirst())
        guard digits.count == 6, let value = UInt32(String(digits), radix: 16) else { return nil }
        return ODFColor(red: UInt8(value >> 16), green: UInt8((value >> 8) & 0xFF), blue: UInt8(value & 0xFF))
    }

    private static func document(_ formula: ODFNode, tex: String, mode: MathMode, tag: String?, fidelity: ODFDocument.Fidelity,
                                 diagnostics: [Diagnostic], macros: [String: String], linkTarget: String?) -> ODFDocument {
        var presentation = ODFMathML.write(formula)
        // `semantics` takes exactly one presentation element; a row of several items is one `mrow`.
        if presentation.isEmpty || formula.isEmpty { presentation = "<mrow/>" }
        let starMath = ODFStarMath.write(formula)
        let display = mode == .display ? " display=\"block\"" : ""
        let math = "<math xmlns=\"" + ODFDocument.namespace + "\"" + display + "><semantics>" + presentation
            + "<annotation encoding=\"StarMath 5.0\">" + ODFXML.escape(starMath) + "</annotation>"
            + "<annotation encoding=\"application/x-tex\">" + ODFXML.escape(tex) + "</annotation></semantics></math>"
        return ODFDocument(math: math, mathML: presentation, starMath: starMath, mode: mode, tag: tag, fidelity: fidelity,
                           diagnostics: diagnostics, macros: macros, linkTarget: linkTarget)
    }
}
