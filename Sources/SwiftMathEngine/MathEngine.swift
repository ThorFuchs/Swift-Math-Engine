import SwiftMathModel

/// Public boundary with explicit absent dependencies. Does not parse, prepare, lay out,
/// draw, export, invoke JS, or return successful blank stand-ins by default.
package final class MathEngine {
    private let compiler: (any CompatibilityCompiling)?
    private let preparer: (any MathResourcePreparing)?
    private let layouter: (any MathLayingOut)?
    private let exporter: (any CoreExporting)?
    package init(compiler: (any CompatibilityCompiling)? = nil,
                preparer: (any MathResourcePreparing)? = nil,
                layouter: (any MathLayingOut)? = nil,
                exporter: (any CoreExporting)? = nil) {
        self.compiler = compiler; self.preparer = preparer
        self.layouter = layouter; self.exporter = exporter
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
        guard let exporter else { return .unavailable([missing(.mathML)]) }
        let result = try exporter.export(notation, target: target)
        if case .exported(let bundle) = result, bundle.notation != notation || bundle.coreSnapshot != target {
            throw ContractError.invalid("Exporter dependency returned different notation/target")
        }
        return result
    }
    private func missing(_ component: Diagnostic.Component) -> Diagnostic {
        .init(code: .unsupportedFeature, severity: .error, component: component, sourceProfile: .katex019,
              message: "No \(component.rawValue) implementation is installed in this engine instance")
    }
}
