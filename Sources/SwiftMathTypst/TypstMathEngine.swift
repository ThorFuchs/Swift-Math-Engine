import Foundation
@_exported import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

/// What a Typst export does when part of a formula has no exact Typst form.
public enum TypstExportPolicy: Hashable, Sendable {
    /// Every approximation fails the render with ``TypstMathFailure``, so that
    /// the caller can fall back to an image of the formula.
    case strict
    /// Approximations are exported and listed in
    /// ``TypstMathDocument/diagnostics``.
    case approximate
}

/// Native Typst math for one formula.
///
/// `body` is Typst math without `$`, ready for a template or a writer that
/// adds the delimiters itself; `markup` is the complete equation.
public struct TypstMathDocument: Hashable, Sendable {
    /// How closely the Typst math follows the formula.
    public enum Fidelity: String, Hashable, Sendable {
        /// The same structure, classes and spacing as KaTeX; glyph shapes come from the document's font.
        case exact
        /// Readable and mathematically the same, but visibly different in places
        /// that ``TypstMathDocument/diagnostics`` lists.
        case approximate
    }
    /// Typst math without `$`, for example `frac(a, b) + sqrt(x)`.
    public let body: String
    /// Whether the formula is a display formula.
    public let display: Bool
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
    public var markup: String { display ? "$ " + body + " $" : "$" + body + "$" }
}

/// A formula that the engine could not turn into Typst math.
public struct TypstMathFailure: Error, Sendable {
    /// The stage of a render that failed.
    public enum Stage: String, Sendable {
        /// The options or budgets are invalid.
        case request
        /// The TeX source was rejected.
        case source
        /// The formula has no exact Typst form and the policy is ``TypstExportPolicy/strict``.
        case export
    }
    /// The stage that failed.
    public let stage: Stage
    /// A short description of the failure.
    public let message: String
    /// The problems behind the failure, with their source positions.
    public let diagnostics: [Diagnostic]
    init(_ stage: Stage, _ message: String, diagnostics: [Diagnostic] = []) {
        self.stage = stage; self.message = message; self.diagnostics = diagnostics
    }
}

extension TypstMathFailure: LocalizedError, CustomStringConvertible {
    /// The failure's ``message``, for `localizedDescription` and error reports.
    public var errorDescription: String? { message }
    /// The failure's ``message``.
    public var description: String { message }
}

/// Converts TeX to native Typst math, as KaTeX 0.19.1 reads it, on every platform.
///
/// ```swift
/// var source = "The quotient\n"
/// let document = try TypstMathEngine().render(#"\frac{a}{b}"#, mode: .display)
/// source += document.markup    // $ frac(a, b) $
/// ```
///
/// The output compiles with Typst ``typstVersion`` and keeps KaTeX's spacing.
/// It never contains code from the source: `#` only appears in fixed
/// templates of the exporter, and the source's text only as escaped
/// characters and strings.
///
/// The engine holds no state between calls and can be used from any thread.
public struct TypstMathEngine: Sendable {
    /// The Typst version the output is written for.
    public static let typstVersion = "0.15.1"

    /// An engine. Creating one is cheap: the parser is shared by all engines of a process.
    public init() {}

    private struct Pipeline: Sendable {
        let registry: RegistrySnapshot
        let compiler: TeXCompiler
    }
    private static let pipeline = Result { () throws -> Pipeline in
        let registry = try RegistrySnapshot.w24EverydaySourceShared()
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
    /// - Throws: ``TypstMathFailure`` when the options are invalid, when the
    ///   source is rejected and `options.throwOnError` is true, or when the
    ///   policy is strict and the formula has no exact Typst form.
    public func render(_ tex: String, mode: MathMode = .inline, options: RenderOptions = .init(),
                       budgets: EngineBudgets = .init(), policy: TypstExportPolicy = .approximate,
                       links: Bool = false) throws -> TypstMathDocument {
        let pipeline: Pipeline
        do {
            try budgets.validate()
            try options.validate()
            pipeline = try Self.pipeline.get()
        } catch {
            throw TypstMathFailure(.request, ContractError.message(for: error))
        }
        let request: CompileRequest
        do {
            let source = SourceDocument(key: .init(documentID: "typst", revision: 0), text: tex, profile: .katex0191)
            request = try CompileRequest(sources: .init(primary: source), registry: pipeline.registry.identity, mode: mode,
                                         budgets: budgets, options: options)
        } catch {
            throw TypstMathFailure(.request, ContractError.message(for: error))
        }
        let outcome: CompileOutcome
        do { outcome = try pipeline.compiler.compile(request) } catch {
            throw TypstMathFailure(.source, ContractError.message(for: error))
        }
        let display = mode == .display
        switch outcome {
        case .compiled(let notation):
            let export = TypstExporter(notation, links: links).export()
            if policy == .strict && export.level != .exact || export.level == .impossible {
                throw TypstMathFailure(.export, "The formula has no exact Typst form", diagnostics: export.diagnostics)
            }
            let macros = options.macros(adding: TeXExpansionStage.globalDefinitions(tex, options: options, budgets: budgets))
            return TypstMathDocument(body: export.body, display: display, tag: export.tag,
                                     fidelity: export.level == .exact ? .exact : .approximate,
                                     diagnostics: export.diagnostics, macros: macros)
        case .rejected(let diagnostics):
            guard !options.throwOnError else { throw TypstMathFailure(.source, "Source compilation failed", diagnostics: diagnostics) }
            if policy == .strict { throw TypstMathFailure(.source, "Source compilation failed", diagnostics: diagnostics) }
            // KaTeX shows a rejected formula as its source in the error color.
            let color = RenderOptions.hexColor(options.errorColor) ?? "#cc0000"
            let body = "text(fill: #rgb(\"" + color + "\"), " + TypstSyntax.string(tex) + ")"
            return TypstMathDocument(body: body, display: display, tag: nil, fidelity: .approximate,
                                     diagnostics: diagnostics, macros: options.macros)
        case .notRun:
            throw TypstMathFailure(.source, "Source compilation failed")
        }
    }
}
