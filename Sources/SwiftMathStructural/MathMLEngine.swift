import Foundation
@_exported import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

/// Presentation MathML for one formula. `stylesheet` is the CSS the markup
/// expects; `diagnostics` are non-fatal notes from the export.
public struct MathMLDocument: Hashable, Sendable {
    public let markup: String
    public let stylesheet: String
    public let diagnostics: [Diagnostic]
}

/// A formula that the engine could not turn into MathML.
public struct MathMLFailure: Error, Sendable {
    public enum Stage: String, Sendable { case request, source, export }
    public let stage: Stage
    public let message: String
    public let diagnostics: [Diagnostic]
    init(_ stage: Stage, _ message: String, diagnostics: [Diagnostic] = []) {
        self.stage = stage; self.message = message; self.diagnostics = diagnostics
    }
}

/// Portable TeX-to-MathML conversion on the single public source profile.
///
/// Macro expansion runs once before parsing; the one grammar then reads the
/// expanded tokens (ADR 0001).
public struct MathMLEngine: Sendable {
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
                        exporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26))
    }

    public func render(_ tex: String, mode: MathMode = .inline,
                       budgets: EngineBudgets = .init()) throws -> MathMLDocument {
        let pipeline: Pipeline
        do {
            try budgets.validate()
            pipeline = try Self.pipeline.get()
        } catch {
            throw MathMLFailure(.request, String(describing: error))
        }
        let (registry, compiler, exporter) = (pipeline.registry, pipeline.compiler, pipeline.exporter)
        func request(_ profile: SourceProfile) throws -> CompileRequest {
            let source = SourceDocument(key: .init(documentID: "mathml", revision: 0), text: tex, profile: profile)
            do {
                return try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: mode, budgets: budgets)
            } catch {
                throw MathMLFailure(.request, String(describing: error))
            }
        }
        let standard = try request(.katex0191)

        let notation: ValidatedNotationDocument
        switch try sourceStage({ try compiler.compile(standard) }) {
        case .compiled(let compiled): notation = compiled
        case .rejected(let diagnostics): throw MathMLFailure(.source, "Source compilation failed", diagnostics: diagnostics)
        case .notRun: throw MathMLFailure(.source, "Source compilation failed")
        }
        return try document(from: exportStage { try exporter.export(notation, target: .presentationW23) })
    }

    private func document(from outcome: CoreExportOutcome) throws -> MathMLDocument {
        switch outcome {
        case .exported(let bundle):
            return MathMLDocument(markup: bundle.markup, stylesheet: bundle.css, diagnostics: bundle.diagnostics)
        case .unavailable(let d), .unsupported(let d), .failed(let d):
            throw MathMLFailure(.export, "MathML export did not complete", diagnostics: d)
        }
    }

    private func sourceStage<T>(_ body: () throws -> T) throws -> T {
        do { return try body() } catch { throw MathMLFailure(.source, String(describing: error)) }
    }

    private func exportStage<T>(_ body: () throws -> T) throws -> T {
        do { return try body() } catch { throw MathMLFailure(.export, String(describing: error)) }
    }
}
