import Foundation
import SwiftMathModel
import SwiftMathMathML
import SwiftMathTeX

extension HeadlessEngine {
    /// Renders one formula with the one grammar and the one layout of the
    /// selected backend (ADR 0001). With `options.throwOnError` false, a
    /// source that does not compile is drawn as its text in the error colour,
    /// as KaTeX does, and its errors are returned in `diagnostics`.
    public func render(_ request: HeadlessRequest) throws -> HeadlessResult {
        do { try request.options.validate() } catch { throw HeadlessFailure(.request, String(describing: error)) }
        do {
            var result = try renderSource(request)
            result.macros = request.options.macros(adding:
                TeXExpansionStage.globalDefinitions(request.source, options: request.options, budgets: request.budgets))
            return result
        } catch let failure as HeadlessFailure where failure.stage == .source && !request.options.throwOnError {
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
