import Foundation
import SwiftMathModel
import SwiftMathMathML
import SwiftMathTeX

extension FormulaRenderer {
    /// Renders one formula.
    ///
    /// With `options.throwOnError` false, a source that does not compile is
    /// drawn as its text in the error colour, as KaTeX does, and its errors
    /// are returned in ``RenderResult/diagnostics``.
    ///
    /// - Parameter request: The formula, its output and how to draw it.
    /// - Returns: The encoded output with its metrics and frame.
    /// - Throws: ``RenderFailure`` when the request is out of range, the
    ///   source is rejected and `throwOnError` is true, a budget is exceeded,
    ///   or a font cannot be opened. Its ``RenderFailure/stage`` says which.
    public func render(_ request: RenderRequest) throws -> RenderResult {
        do { try request.options.validate() } catch { throw RenderFailure(.request, ContractError.message(for: error)) }
        do {
            var result = try renderSource(request)
            result.macros = request.options.macros(adding:
                TeXExpansionStage.globalDefinitions(request.source, options: request.options, budgets: request.budgets))
            return result
        } catch let failure as RenderFailure where failure.stage == .source && !request.options.throwOnError {
            let color = RenderOptions.hexColor(request.options.errorColor) ?? "#cc0000" // validate() checked it
            var result = try renderSource(request.replacingSource(KaTeXErrorSource.source(for: request.source, color: color)))
            if case .presentationMathML = request.output {
                // As KaTeX: the source text itself, annotated with the source.
                result.data = Data(CoreExporter.errorMarkup(source: request.source, color: color,
                                                                display: request.mode == .display).utf8)
            }
            result.diagnostics = failure.diagnostics + result.diagnostics
            result.macros = request.options.macros
            return result
        }
    }
}
