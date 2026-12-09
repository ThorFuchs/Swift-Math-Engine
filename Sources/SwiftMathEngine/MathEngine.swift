import SwiftMathModel

/// Public boundary with explicit absent dependencies. Does not parse, prepare, lay out,
/// draw, export, invoke JS, or return successful blank stand-ins by default.
package final class MathEngine {
    private let compiler: (any CompatibilityCompiling)?
    private let preparer: (any MathResourcePreparing)?
    private let layouter: (any MathLayingOut)?
    private let exporter: (any CoreExporting)?
    private let textCompiler: (any TextCompiling)?
    private let textExporter: (any TextCoreExporting)?
    private let textKaTeXLayouter: (any TextKaTeXLayingOut)?
    private let textKaTeXStyledLayouter: (any TextKaTeXStyledLayingOut)?
    private let textKaTeXUnicodeLayouter: (any TextKaTeXUnicodeLayingOut)?
    private let textKaTeXAccentLayouter: (any TextKaTeXAccentLayingOut)?
    private let textOpenTypeLayouter: (any TextOpenTypeLayingOut)?
    package init(compiler: (any CompatibilityCompiling)? = nil,
                preparer: (any MathResourcePreparing)? = nil,
                layouter: (any MathLayingOut)? = nil,
                exporter: (any CoreExporting)? = nil,
                textCompiler: (any TextCompiling)? = nil,
                textExporter: (any TextCoreExporting)? = nil,
                textKaTeXLayouter: (any TextKaTeXLayingOut)? = nil,
                textOpenTypeLayouter: (any TextOpenTypeLayingOut)? = nil,
                textKaTeXStyledLayouter: (any TextKaTeXStyledLayingOut)? = nil,
                textKaTeXUnicodeLayouter: (any TextKaTeXUnicodeLayingOut)? = nil,
                textKaTeXAccentLayouter: (any TextKaTeXAccentLayingOut)? = nil) {
        self.compiler = compiler; self.preparer = preparer
        self.layouter = layouter; self.exporter = exporter
        self.textCompiler = textCompiler
        self.textExporter = textExporter
        self.textKaTeXLayouter = textKaTeXLayouter
        self.textOpenTypeLayouter = textOpenTypeLayouter
        self.textKaTeXStyledLayouter = textKaTeXStyledLayouter
        self.textKaTeXUnicodeLayouter = textKaTeXUnicodeLayouter
        self.textKaTeXAccentLayouter = textKaTeXAccentLayouter
    }

    package func layoutAccentTextKaTeX(_ request: TextKaTeXStyledRequest) throws -> NativeOutcome {
        guard let textKaTeXAccentLayouter else { return .unavailable([missing(.layout)]) }
        let outcome = try textKaTeXAccentLayouter.layoutAccentTextKaTeX(request)
        if case .laidOut(let result) = outcome,
           result.request.notation != request.compilation.notation || result.request.resources != request.spaces.resources {
            throw ContractError.invalid("Accent text layout returned another document or font closure")
        }
        return outcome
    }

    package func layoutUnicodeTextKaTeX(_ request: TextKaTeXStyledRequest) throws -> NativeOutcome {
        guard let textKaTeXUnicodeLayouter else { return .unavailable([missing(.layout)]) }
        let outcome = try textKaTeXUnicodeLayouter.layoutUnicodeTextKaTeX(request)
        if case .laidOut(let result) = outcome,
           result.request.notation != request.compilation.notation || result.request.resources != request.spaces.resources {
            throw ContractError.invalid("Unicode text layout returned another document or font closure")
        }
        return outcome
    }

    package func layoutStyledTextKaTeX(_ request: TextKaTeXStyledRequest) throws -> NativeOutcome {
        guard let textKaTeXStyledLayouter else { return .unavailable([missing(.layout)]) }
        let outcome = try textKaTeXStyledLayouter.layoutStyledTextKaTeX(request)
        if case .laidOut(let result) = outcome,
           result.request.notation != request.compilation.notation || result.request.resources != request.spaces.resources {
            throw ContractError.invalid("Styled text layout returned another document or font closure")
        }
        return outcome
    }

    package func layoutTextOpenType(_ projection: TextOpenTypeProjection, request: LayoutRequest) throws -> NativeOutcome {
        guard let textOpenTypeLayouter else { return .unavailable([missing(.layout)]) }
        let outcome = try textOpenTypeLayouter.layoutTextOpenType(projection, request: request)
        if case .laidOut(let result) = outcome,
           result.request != request || result.request.notation != projection.compilation.notation {
            throw ContractError.invalid("OpenType text layout returned another request or document")
        }
        return outcome
    }

    package func layoutTextKaTeX(_ request: TextKaTeXLayoutRequest) throws -> NativeOutcome {
        guard let textKaTeXLayouter else { return .unavailable([missing(.layout)]) }
        let outcome = try textKaTeXLayouter.layoutTextKaTeX(request)
        if case .laidOut(let result) = outcome,
           result.request.notation != request.compilation.notation || result.request.resources != request.space.resources {
            throw ContractError.invalid("Text layout returned another document or font closure")
        }
        return outcome
    }

    package func exportText(_ compilation: AuthenticatedTextCompilation,
                           target: CoreTarget = .presentationW23) throws -> CoreExportOutcome {
        guard let textExporter else { return .unavailable([missing(.core)]) }
        let outcome = try textExporter.exportText(compilation, target: target)
        if case .exported(let bundle) = outcome,
           bundle.notation != compilation.notation || bundle.coreSnapshot != target {
            throw ContractError.invalid("Text exporter returned a different document or target")
        }
        return outcome
    }

    package func compileText(_ request: TextCompileRequest) throws -> TextCompilationAvailability {
        guard let textCompiler else { return .unavailable([missing(.source)]) }
        let outcome = try textCompiler.compileText(request)
        if case .compiled(let compilation) = outcome, compilation.request != request {
            throw ContractError.invalid("Text compiler returned authority for a different request")
        }
        return .completed(outcome)
    }

    /// Inspection never transfers authority: reactivation recompiles the exact
    /// current request using the installed frontend.
    package func recompileTextInspection(_ inspection: TextCompilationInspection,
                                        current request: TextCompileRequest) throws -> TextCompilationAvailability {
        guard inspection.request == request else { throw ContractError.invalid("Text inspection belongs to another request") }
        return try compileText(request)
    }
    package func compile(_ request: CompileRequest) throws -> CompilationAvailability {
        guard let compiler else { return .unavailable([missing(.source)]) }
        let outcome = try compiler.compile(request)
        if case .notRun = outcome { throw ContractError.invalid("Compiler dependency returned notRun") }
        // Reuse the source/provenance/budget/manual-producer gate instead of a parallel validator.
        _ = try EngineObservation(token: .init(id: "facade-validation", generation: 0),
            request: request, compile: outcome, native: .notImplemented, core: nil, comparison: .notRun)
        return .completed(outcome)
    }
    package func prepare(_ request: ResourcePreparationRequest) throws -> ResourcePreparationOutcome {
        guard let preparer else { return .unavailable([missing(.resources)]) }
        let result = try preparer.prepare(request)
        if case .prepared(let receipt) = result, receipt.request != request {
            throw ContractError.invalid("Prepared resource receipt belongs to a different request")
        }
        return result
    }
    package func layout(_ request: LayoutRequest) throws -> NativeOutcome {
        guard let layouter else { return .unavailable([missing(.layout)]) }
        let result = try layouter.layout(request)
        if case .laidOut(let layout) = result, layout.request != request {
            throw ContractError.invalid("Layout dependency returned a different request")
        }
        return result
    }
    package func export(_ notation: ValidatedNotationDocument, target: CoreTarget = .candidate2025) throws -> CoreExportOutcome {
        guard let exporter else { return .unavailable([missing(.core)]) }
        let result = try exporter.export(notation, target: target)
        if case .exported(let bundle) = result, bundle.notation != notation || bundle.coreSnapshot != target {
            throw ContractError.invalid("Exporter dependency returned different notation/target")
        }
        return result
    }
    private func missing(_ backend: Backend) -> Diagnostic {
        .init(code: .unsupportedFeature, severity: .error, backend: backend, sourceProfile: .katex019,
              message: "No \(backend.rawValue) implementation is installed in this engine instance")
    }
}
