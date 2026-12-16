import Foundation
@_exported import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

/// What a Typst export does when part of a formula has no exact Typst form.
public enum TypstExportPolicy: Hashable, Sendable {
    /// Every approximation fails the render with ``FormulaFailure``, so that
    /// the caller can fall back to an image of the formula.
    case strict
    /// Approximations are exported and listed in
    /// ``TypstDocument/diagnostics``.
    case approximate
}

/// Native Typst math for one formula.
///
/// `body` is Typst math without `$`, ready for a template or a writer that
/// adds the delimiters itself; `markup` is the complete equation.
public struct TypstDocument: Hashable, Sendable {
    /// How closely the Typst math follows the formula.
    public enum Fidelity: String, Hashable, Sendable {
        /// The same structure, classes and spacing as KaTeX; glyph shapes come from the document's font.
        case exact
        /// Readable and mathematically the same, but visibly different in places
        /// that ``TypstDocument/diagnostics`` lists.
        case approximate
    }
    /// Typst math without `$`, for example `frac(a, b) + sqrt(x)`.
    public let body: String
    /// Inline or display style, as the formula was rendered.
    public let mode: MathMode
    /// The equation number KaTeX would show, such as `(3)` for `\tag{3}`.
    /// Typst numbers whole equations, so it is not part of the body; a
    /// document can number the equation itself.
    public let tag: String?
    /// How closely the body follows the formula.
    public let fidelity: Fidelity
    /// One note for each approximation, with its source span, and the notes of
    /// a formula rendered as its source text.
    public let diagnostics: [Diagnostic]
    /// The render options' macros with the formula's global definitions, to
    /// pass as the next formula's `macros`.
    public let macros: [String: String]

    /// The equation: `$body$` inline, `$ body $` in display mode.
    public var markup: String { mode == .display ? "$ " + body + " $" : "$" + body + "$" }
}


/// Converts TeX to native Typst math, as KaTeX 0.19.1 reads it, on every platform.
///
/// ```swift
/// var source = "The quotient\n"
/// let document = try TypstEngine().render(#"\frac{a}{b}"#, mode: .display)
/// source += document.markup    // $ frac(a, b) $
/// ```
///
/// The output compiles with Typst ``typstVersion`` and keeps KaTeX's spacing.
/// It never contains code from the source: `#` only appears in fixed
/// templates of the exporter, and the source's text only as escaped
/// characters and strings.
///
/// The engine holds no state between calls and can be used from any thread.
public struct TypstEngine: Sendable {
    /// The Typst version the output is written for.
    public static let typstVersion = "0.15.1"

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
    ///   - links: Whether `\href` and `\url` become Typst links, when
    ///     `options.trust` trusts them. Off by default: the content is
    ///     exported and the target dropped.
    /// - Returns: The Typst math, its fidelity and any notes.
    /// - Throws: ``FormulaFailure`` when the options are invalid, when the
    ///   source is rejected and `options.throwOnError` is true, or when the
    ///   policy is strict and the formula has no exact Typst form.
    public func render(_ tex: String, mode: MathMode = .inline, options: RenderOptions = .init(),
                       budgets: EngineBudgets = .init(), policy: TypstExportPolicy = .approximate,
                       links: Bool = false) throws -> TypstDocument {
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
            let source = SourceDocument(key: .init(documentID: "typst", revision: 0), text: tex, profile: .katex0191)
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
            let export = TypstExporter(notation, links: links).export()
            if policy == .strict && export.level != .exact || export.level == .impossible {
                throw FormulaFailure(.export, "The formula has no exact Typst form", diagnostics: export.diagnostics)
            }
            let macros = options.macros(adding: TeXExpansionStage.globalDefinitions(tex, options: options, budgets: budgets))
            return TypstDocument(body: export.body, mode: mode, tag: export.tag,
                                     fidelity: export.level == .exact ? .exact : .approximate,
                                     diagnostics: export.diagnostics, macros: macros)
        case .rejected(let diagnostics):
            guard !options.throwOnError else { throw FormulaFailure(.source, "Source compilation failed", diagnostics: diagnostics) }
            if policy == .strict { throw FormulaFailure(.source, "Source compilation failed", diagnostics: diagnostics) }
            // KaTeX shows a rejected formula as its source in the error color.
            let color = RenderOptions.hexColor(options.errorColor) ?? "#cc0000"
            let body = "text(fill: #rgb(\"" + color + "\"), " + TypstSyntax.string(tex) + ")"
            return TypstDocument(body: body, mode: mode, tag: nil, fidelity: .approximate,
                                     diagnostics: diagnostics, macros: options.macros)
        case .notRun:
            throw FormulaFailure(.source, "Source compilation failed")
        }
    }
}
