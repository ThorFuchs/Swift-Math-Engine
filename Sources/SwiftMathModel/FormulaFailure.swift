import Foundation

/// A formula that an engine could not render. Every engine and every
/// validating initializer throws this one type, so one `catch` handles them all.
///
/// ```swift
/// do {
///     _ = try MathMLEngine().render(#"\frac{a}{"#)
/// } catch let failure as FormulaFailure {
///     print(failure.stage, failure.message, failure.diagnostics.first?.message ?? "")
/// }
/// ```
public struct FormulaFailure: Error, Hashable, Sendable {
    /// The stage of a render that failed.
    public enum Stage: String, Hashable, Sendable {
        /// The options, budgets or request values are invalid.
        case request
        /// The TeX source was rejected.
        case source
        /// A font could not be opened or checked.
        case resources
        /// The formula could not be laid out.
        case layout
        /// The formula could not be expressed in the output format, such as
        /// MathML, or in Typst under the `strict` export policy.
        case export
        /// The laid-out formula could not be drawn.
        case drawing
        /// The result could not be encoded or written.
        case output
        /// The task running the render was cancelled.
        case cancelled
    }

    /// The stage that failed.
    public let stage: Stage
    /// A short description of the failure.
    public let message: String
    /// The errors behind the failure, with their source positions.
    public let diagnostics: [Diagnostic]

    package init(_ stage: Stage, _ message: String, diagnostics: [Diagnostic] = []) {
        self.stage = stage; self.message = message; self.diagnostics = diagnostics
    }

    /// A failure of `stage` for an error from inside the engine; a
    /// ``FormulaFailure`` passes through with its own stage.
    package static func wrapping(_ error: any Error, as stage: Stage) -> FormulaFailure {
        if let failure = error as? FormulaFailure { return failure }
        return FormulaFailure(stage, ContractError.message(for: error))
    }
}

extension FormulaFailure: LocalizedError, CustomStringConvertible {
    /// The failure's ``message``, for `localizedDescription` and error reports.
    public var errorDescription: String? { message }
    /// The failure's ``message``.
    public var description: String { message }
}
