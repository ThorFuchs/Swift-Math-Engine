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
/// The profile is the union of every source route the engine has. Routes run
/// in a fixed order: the standard math grammar, the shared macro and text
/// grammars from newest to oldest, the earlier macro selections, then the
/// inline text grammars. The first route that compiles the source and
/// exports MathML wins, so a source that an earlier route already handles
/// keeps that route's output. A source that every route rejects fails with the
/// diagnostics of the standard, newest shared and newest text grammars.
public struct MathMLEngine: Sendable {
    public init() {}

    /// The pinned registry with its compiler and exporters. They hold no
    /// per-request state, so they are built once per process.
    private struct Pipeline: Sendable {
        let registry: RegistrySnapshot
        let compiler: TeXCompiler
        let exporter: CoreExporter
        let textExporter: CoreExporter
    }
    private static let pipeline = Result { () throws -> Pipeline in
        let registry = try RegistrySnapshot.w24EverydaySourceShared()
        return Pipeline(registry: registry, compiler: TeXCompiler(registry: registry),
                        exporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26),
                        textExporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .textStylesV2))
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
        let (registry, compiler, exporter, textExporter) = (pipeline.registry, pipeline.compiler, pipeline.exporter, pipeline.textExporter)
        func request(_ profile: SourceProfile) throws -> CompileRequest {
            let source = SourceDocument(key: .init(documentID: "mathml", revision: 0), text: tex, profile: profile)
            do {
                return try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: mode, budgets: budgets)
            } catch {
                throw MathMLFailure(.request, String(describing: error))
            }
        }
        let standard = try request(.katex0191)

        var reported: [Diagnostic] = []
        var exportFailure: MathMLFailure?
        func attempt(_ body: () throws -> MathMLDocument?) -> MathMLDocument? {
            do { return try body() } catch let failure as MathMLFailure {
                if failure.stage == .export, exportFailure == nil { exportFailure = failure }
                return nil
            } catch { return nil }
        }

        if let document = attempt({
            switch try sourceStage({ try compiler.compile(standard) }) {
            case .compiled(let notation):
                return try document(from: exportStage { try exporter.export(notation, target: .presentationW23) })
            case .rejected(let diagnostics): reported += diagnostics; return nil
            case .notRun: return nil
            }
        }) { return document }
        if ProcessInfo.processInfo.environment["SM_EXPAND"] != nil {
            if let exportFailure { throw exportFailure }
            throw MathMLFailure(.source, "Source compilation failed", diagnostics: reported)
        }

        for selection in LatestRoutes.macro {
            if let document = attempt({
                let selected = try sourceStage { try MacroCompileRequest(compile: standard, selection: selection) }
                switch try sourceStage({ try compiler.compileMacro(selected) }) {
                case .compiled(let compilation):
                    return try document(from: exportStage { try exporter.exportMacro(compilation) })
                case .rejected(let diagnostics):
                    if selection == LatestRoutes.macro.first { reported += diagnostics }
                    return nil
                }
            }) { return document }
        }

        if mode == .inline {
            for selection in LatestRoutes.text {
                if let document = attempt({
                    let selected = try sourceStage { try TextCompileRequest(compile: request(selection.sourceProfile), selection: selection) }
                    switch try sourceStage({ try compiler.compileText(selected) }) {
                    case .compiled(let compilation):
                        return try document(from: exportStage { try textExporter.exportText(compilation, target: .presentationW23) })
                    case .rejected(let diagnostics):
                        if selection == LatestRoutes.text.first { reported += diagnostics }
                        return nil
                    }
                }) { return document }
            }
        }

        if let exportFailure { throw exportFailure }
        throw MathMLFailure(.source, "Source compilation failed", diagnostics: reported)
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

/// The internal routes behind the public profile, in the order they are tried
/// after the standard math grammar. On the coverage corpus the older macro
/// selections (sharedV1–V14, builtins, definitions, structures, symbols) and
/// text selections V1–V3 win no input that these do not already render the same
/// way (golden corpus, ADR 0001), so they are no longer tried.
package enum LatestRoutes {
    package static let macro: [MacroSelection] = [.latest]
    /// Inline only.
    package static let text: [TextSelection] = [.inlineTextV4]
}
