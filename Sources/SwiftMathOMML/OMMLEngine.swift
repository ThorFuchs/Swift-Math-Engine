import Foundation
@_exported import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

/// What an OMML export does when part of a formula has no exact OMML form.
public enum OMMLExportPolicy: Hashable, Sendable {
    /// Every approximation fails the render with ``FormulaFailure``, so that
    /// the caller can fall back to an image of the formula.
    case strict
    /// Approximations are exported and listed in ``OMMLDocument/diagnostics``.
    case approximate
}

/// Office Math (OMML) for one formula, ready for a Word document.
///
/// ``oMath`` is one `m:oMath` element for a paragraph's runs; ``oMathPara``
/// wraps it in `m:oMathPara` for a display formula of its own paragraph.
/// Neither declares namespaces: the document declares ``namespaces`` once on
/// its root element.
public struct OMMLDocument: Hashable, Sendable {
    /// How closely the OMML follows the formula.
    public enum Fidelity: String, Hashable, Sendable {
        /// The same structure, characters, scripts, limits, fences, alphabets
        /// and colors as KaTeX; spacing and glyphs come from the Office math
        /// engine and the document's math font.
        case exact
        /// Readable and mathematically the same, but visibly different in
        /// places that ``OMMLDocument/diagnostics`` lists.
        case approximate
    }
    /// One `m:oMath` element with no namespace declarations.
    public let oMath: String
    /// `m:oMathPara` around ``oMath`` for a display formula; nil inline.
    public let oMathPara: String?
    /// Inline or display style, as the formula was rendered.
    public let mode: MathMode
    /// The equation number KaTeX would show, such as `(3)` for `\tag{3}`.
    /// It is not part of the OMML; the document places it.
    public let tag: String?
    /// How closely the OMML follows the formula.
    public let fidelity: Fidelity
    /// One note for each approximation, with its source span, and the notes of
    /// a formula rendered as its source text. An approximation has the code
    /// ``Diagnostic/Code/fidelityLoss``, the component
    /// ``Diagnostic/Component/notation`` and a feature ID that starts with
    /// `omml.`.
    public let diagnostics: [Diagnostic]
    /// The render options' macros with the formula's global definitions, to
    /// pass as the next formula's `macros`.
    public let macros: [String: String]
    /// The target of a trusted `\href` or `\url` around the whole formula,
    /// when the render asked for links. A Word document links the formula
    /// with a `w:hyperlink` around ``oMath``.
    public let linkTarget: String?

    /// The element a document inserts: ``oMathPara`` for display formulas,
    /// ``oMath`` inline.
    public var element: String { oMathPara ?? oMath }

    /// The namespaces of the element's prefixes, for the document's root.
    public static let namespaces: [String: String] = [
        "m": "http://schemas.openxmlformats.org/officeDocument/2006/math",
        "w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main",
    ]
}

/// Converts TeX to Office Math (OMML, ECMA-376 Part 1 §22.1), as KaTeX 0.19.1
/// reads it, on every platform. Word and LibreOffice open the result as
/// editable equations.
///
/// ```swift
/// let document = try OMMLEngine().render(#"\frac{a}{b}"#, mode: .display)
/// let paragraph = "<w:p>" + document.element + "</w:p>"
/// ```
///
/// The output is deterministic and never contains markup from the source:
/// the source's text only reaches it as escaped text of `m:t` and `w:t`.
///
/// The engine holds no state between calls and can be used from any thread.
public struct OMMLEngine: Sendable {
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
    ///   - options: KaTeX's render options. `fleqn` aligns a display formula left.
    ///   - budgets: Limits on the work of this render.
    ///   - policy: Whether approximations are exported or fail the render.
    ///   - links: Whether a trusted `\href` or `\url` around the whole formula
    ///     is returned as ``OMMLDocument/linkTarget``. Off by default: the
    ///     content is exported and the target dropped.
    /// - Returns: The OMML, its fidelity and any notes.
    /// - Throws: ``FormulaFailure`` when the options are invalid, when the
    ///   source is rejected and `options.throwOnError` is true, or when the
    ///   policy is strict and the formula has no exact OMML form.
    public func render(_ tex: String, mode: MathMode = .inline, options: RenderOptions = .init(),
                       budgets: EngineBudgets = .init(), policy: OMMLExportPolicy = .approximate,
                       links: Bool = false) throws -> OMMLDocument {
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
            let source = SourceDocument(key: .init(documentID: "omml", revision: 0), text: tex, profile: .katex0191)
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
            let export = OMMLExporter(notation, links: links).export()
            if policy == .strict && export.level != .exact || export.level == .impossible {
                throw FormulaFailure(.export, "The formula has no exact OMML form", diagnostics: export.diagnostics)
            }
            let macros = options.macros(adding: TeXExpansionStage.globalDefinitions(tex, options: options, budgets: budgets))
            return Self.document(export.objects, mode: mode, fleqn: options.fleqn, tag: export.tag,
                                 fidelity: export.level == .exact ? .exact : .approximate,
                                 diagnostics: export.diagnostics, macros: macros, linkTarget: export.linkTarget)
        case .rejected(let diagnostics):
            guard !options.throwOnError else { throw FormulaFailure(.source, "Source compilation failed", diagnostics: diagnostics) }
            if policy == .strict { throw FormulaFailure(.source, "Source compilation failed", diagnostics: diagnostics) }
            // KaTeX shows a rejected formula as its source in the error color.
            let color = RenderOptions.hexColor(options.errorColor) ?? "#cc0000"
            var properties = OMMLRunProperties()
            properties.normalText = true
            properties.color = String(color.dropFirst()).uppercased()
            let run = OMMLXML.run(tex, properties)
            return Self.document(run, mode: mode, fleqn: options.fleqn, tag: nil, fidelity: .approximate,
                                 diagnostics: diagnostics, macros: options.macros, linkTarget: nil)
        case .notRun:
            throw FormulaFailure(.source, "Source compilation failed")
        }
    }

    private static func document(_ objects: String, mode: MathMode, fleqn: Bool, tag: String?, fidelity: OMMLDocument.Fidelity,
                                 diagnostics: [Diagnostic], macros: [String: String], linkTarget: String?) -> OMMLDocument {
        let oMath = "<m:oMath>" + objects + "</m:oMath>"
        var para: String?
        if mode == .display {
            // Alignment comes from the document's m:defJc unless the formula asks for fleqn.
            let properties = fleqn ? "<m:oMathParaPr><m:jc m:val=\"left\"/></m:oMathParaPr>" : ""
            para = "<m:oMathPara>" + properties + oMath + "</m:oMathPara>"
        }
        return OMMLDocument(oMath: oMath, oMathPara: para, mode: mode, tag: tag, fidelity: fidelity,
                            diagnostics: diagnostics, macros: macros, linkTarget: linkTarget)
    }
}
