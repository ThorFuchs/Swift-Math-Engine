import SwiftMathModel
import SwiftMathQuartz
import SwiftMathSwiftUI

/// Compiled guide examples, not a production orchestration service or new model.
/// The host owns source freshness, scheduling, errors and the native owner's lifetime.
enum D02HostIntegrationExamples {
    static let guideRevision = "D02.host-guide.v1"

    /// Read currentToken/currentRequest from authoritative UI state at publication,
    /// not from the obsolete job's captures. The host clears stale presentation on edit.
    @MainActor
    static func viewIfCurrent(_ result: EngineObservation,
                              currentToken: RequestToken, currentRequest: CompileRequest,
                              artifact: QuartzPDFArtifact?, accessibilityDescription: String,
                              drawDiagnostics: [Diagnostic] = []) throws -> MathFormulaView? {
        guard result.token == currentToken, result.request == currentRequest else { return nil }
        return try MathFormulaView(outcome: result.native, artifact: artifact,
            accessibilityDescription: accessibilityDescription, drawDiagnostics: drawDiagnostics)
    }
}
