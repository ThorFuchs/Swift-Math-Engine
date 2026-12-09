import SwiftMathModel

/// Renderer-owned failure using the shared diagnostic vocabulary. The caller supplies
/// source provenance; a display list alone cannot establish a source profile/span.
public struct QuartzDrawingError: Error, Sendable {
    public let code: Diagnostic.Code
    public let message: String

    public func diagnostic(sourceProfile: SourceProfile, spans: [SourceSpan] = []) -> Diagnostic {
        Diagnostic(code: code, severity: .error, backend: .quartz, sourceProfile: sourceProfile,
                   spans: spans, message: message)
    }
}
