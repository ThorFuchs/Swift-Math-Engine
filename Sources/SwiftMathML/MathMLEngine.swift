import Foundation
@_exported import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

/// Presentation MathML for one formula. `stylesheet` is the CSS the markup
/// expects; `diagnostics` are the errors of a formula shown as its source.
///
/// By default the markup carries only what browsers and `stylesheet` read.
/// Rendering with `RenderOptions(provenance: true)` keeps the source span and node id of
/// every element (`data-origin`, `data-node`) and the engine's classification
/// attributes, for tools that map output back to the TeX source.
public struct MathMLDocument: Hashable, Sendable {
    /// The `<math>` element, ready to embed in HTML.
    public let markup: String
    /// The CSS the markup needs. It is the same for every formula of a
    /// release, so a page needs to include it only once. It is empty for a
    /// formula that is shown as its source text because it did not parse.
    public let stylesheet: String
    /// With `throwOnError` false, the errors of a formula that was rendered
    /// as its source text; empty for a formula that rendered.
    public let diagnostics: [Diagnostic]
    /// The render options' macros with the formula's global definitions
    /// (`\gdef`, `\global\def`, and with `globalGroup` every definition
    /// outside a group), as KaTeX leaves them in its macros object. Pass
    /// them as the next formula's `macros` to share definitions.
    public let macros: [String: String]
}

/// A formula that the engine could not turn into MathML.
public struct MathMLFailure: Error, Sendable {
    /// The stage of a render that failed.
    public enum Stage: String, Sendable {
        /// The options or budgets are invalid.
        case request
        /// The TeX source was rejected.
        case source
        /// The formula could not be expressed in MathML.
        case export
    }
    /// The stage that failed.
    public let stage: Stage
    /// A short description of the failure.
    public let message: String
    /// The errors behind the failure, with their source positions.
    public let diagnostics: [Diagnostic]
    init(_ stage: Stage, _ message: String, diagnostics: [Diagnostic] = []) {
        self.stage = stage; self.message = message; self.diagnostics = diagnostics
    }
}

extension MathMLFailure: LocalizedError, CustomStringConvertible {
    /// The failure's ``message``, for `localizedDescription` and error reports.
    public var errorDescription: String? { message }
    /// The failure's ``message``.
    public var description: String { message }
}

/// Converts TeX to Presentation MathML, as KaTeX 0.19.1 does, on every platform.
///
/// ```swift
/// var html = "<p>The quotient</p>\n"
/// let document = try MathMLEngine().render(#"\frac{a}{b}"#, mode: .display)
/// html += document.markup
/// ```
///
/// The engine holds no state between calls and can be used from any thread.
public struct MathMLEngine: Sendable {
    /// An engine. Creating one is cheap: the parser and exporter are shared
    /// by all engines of a process.
    public init() {}

    /// The pinned registry with its compiler and exporters. They hold no
    /// per-request state, so they are built once per process.
    private struct Pipeline: Sendable {
        let registry: RegistrySnapshot
        let compiler: TeXCompiler
        let exporter: CoreExporter
    }
    private static let pipeline = Result { () throws -> Pipeline in
        let registry = try RegistrySnapshot.w24EverydaySourceShared()
        return Pipeline(registry: registry, compiler: TeXCompiler(registry: registry),
                        exporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle))
    }

    /// Renders one formula.
    ///
    /// - Parameters:
    ///   - tex: The TeX source, without math delimiters such as `$`.
    ///   - mode: Inline or display style.
    ///   - options: KaTeX's render options.
    ///   - budgets: Limits on the work of this render.
    /// - Returns: The markup, its stylesheet and any notes.
    /// - Throws: ``MathMLFailure`` when the options are invalid, or when the
    ///   source is rejected and `options.throwOnError` is true.
    public func render(_ tex: String, mode: MathMode = .inline, options: RenderOptions = .init(),
                       budgets: EngineBudgets = .init()) throws -> MathMLDocument {
        let pipeline: Pipeline
        do {
            try budgets.validate()
            try options.validate()
            pipeline = try Self.pipeline.get()
        } catch {
            throw MathMLFailure(.request, ContractError.message(for: error))
        }
        let (registry, compiler, exporter) = (pipeline.registry, pipeline.compiler, pipeline.exporter)
        func request(_ text: String) throws -> CompileRequest {
            let source = SourceDocument(key: .init(documentID: "mathml", revision: 0), text: text, profile: .katex0191)
            do {
                return try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: mode,
                                          budgets: budgets, options: options)
            } catch {
                throw MathMLFailure(.request, ContractError.message(for: error))
            }
        }

        let notation: ValidatedNotationDocument
        switch try sourceStage({ try compiler.compile(request(tex)) }) {
        case .compiled(let compiled): notation = compiled
        case .rejected(let diagnostics):
            guard !options.throwOnError else { throw MathMLFailure(.source, "Source compilation failed", diagnostics: diagnostics) }
            let markup = CoreExporter.errorMarkup(source: tex, color: RenderOptions.hexColor(options.errorColor) ?? "#cc0000",
                                                  display: mode == .display)
            return MathMLDocument(markup: markup, stylesheet: "", diagnostics: diagnostics, macros: options.macros)
        case .notRun: throw MathMLFailure(.source, "Source compilation failed")
        }
        return try document(from: exportStage { try exporter.export(notation, target: .presentationW23) },
                            provenance: options.provenance,
                            macros: options.macros(adding: TeXExpansionStage.globalDefinitions(tex, options: options, budgets: budgets)))
    }

    private func document(from outcome: CoreExportOutcome, provenance: Bool, macros: [String: String]) throws -> MathMLDocument {
        switch outcome {
        case .exported(let bundle):
            // The exporter's fidelity notes describe its internal targets, not
            // the formula, so they stay internal, as in FormulaRenderer.
            let diagnostics = bundle.diagnostics.filter { !($0.component == .mathML && $0.code == .fidelityLoss) }
            return MathMLDocument(markup: provenance ? bundle.markup : CoreExporter.slim(bundle.markup),
                                  stylesheet: bundle.css, diagnostics: diagnostics, macros: macros)
        case .unavailable(let d), .unsupported(let d), .failed(let d):
            throw MathMLFailure(.export, "MathML export did not complete", diagnostics: d)
        }
    }

    private func sourceStage<T>(_ body: () throws -> T) throws -> T {
        do { return try body() } catch { throw MathMLFailure(.source, ContractError.message(for: error)) }
    }

    private func exportStage<T>(_ body: () throws -> T) throws -> T {
        do { return try body() } catch { throw MathMLFailure(.export, ContractError.message(for: error)) }
    }
}
