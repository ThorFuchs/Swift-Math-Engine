import SwiftMathModel

/// Renderer-owned failure using the shared diagnostic vocabulary. The caller supplies
/// source provenance; a display list alone cannot establish a source profile/span.
package struct QuartzDrawingError: Error, Sendable {
    package let code: Diagnostic.Code
    package let message: String

    package func diagnostic(sourceProfile: SourceProfile, spans: [SourceSpan] = []) -> Diagnostic {
        Diagnostic(code: code, severity: .error, component: .drawing, sourceProfile: sourceProfile,
                   spans: spans, message: message)
    }
}
