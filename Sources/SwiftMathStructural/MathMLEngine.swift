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
/// The profile is the union of the engine's two source grammars: the standard
/// math grammar runs first, and a source that it rejects is tried on the
/// macro and text grammar. A source that both reject fails with the
/// diagnostics of both.
public struct MathMLEngine: Sendable {
    public init() {}

    public func render(_ tex: String, mode: MathMode = .inline,
                       budgets: EngineBudgets = .init()) throws -> MathMLDocument {
        let registry: RegistrySnapshot
        let request: CompileRequest
        do {
            try budgets.validate()
            registry = try RegistrySnapshot.w24EverydaySource()
            let source = SourceDocument(key: .init(documentID: "mathml", revision: 0), text: tex, profile: .katex0191)
            request = try CompileRequest(sources: .init(primary: source), registry: registry.identity,
                                         mode: mode, budgets: budgets)
        } catch let failure as MathMLFailure {
            throw failure
        } catch {
            throw MathMLFailure(.request, String(describing: error))
        }
        let compiler = TeXCompiler(registry: registry)
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)

        let standardDiagnostics: [Diagnostic]
        switch try sourceStage({ try compiler.compile(request) }) {
        case .compiled(let notation):
            return try document(from: exportStage { try exporter.export(notation, target: .presentationW23) })
        case .rejected(let diagnostics): standardDiagnostics = diagnostics
        case .notRun: standardDiagnostics = []
        }

        let selected = try sourceStage { try MacroCompileRequest(compile: request, selection: .sharedV15) }
        switch try sourceStage({ try compiler.compileMacro(selected) }) {
        case .compiled(let compilation):
            return try document(from: exportStage { try exporter.exportMacro(compilation) })
        case .rejected(let diagnostics):
            throw MathMLFailure(.source, "Source compilation failed", diagnostics: standardDiagnostics + diagnostics)
        }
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
