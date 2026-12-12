import SwiftMathModel

/// Exact finite bytes frozen by W14.Core.authoring.target.v1. The mu values
/// derive from pinned local quads 1/1.171/1.472, not drawing coordinates.
/// This helper is reached only after the exact authoring selection guard.
enum CoreAuthoringSpace {
    static func width(_ intent: ExplicitSpaceIntent, style: MathStyle) -> String? {
        let tier = style == .script ? 1 : style == .scriptScript ? 2 : 0
        switch intent {
        case .thinMu: return ["0.166666666667em", "0.195166666667em", "0.245333333333em"][tier]
        case .mediumMu: return ["0.222222222222em", "0.260222222222em", "0.327111111111em"][tier]
        case .thickMu: return ["0.277777777778em", "0.325277777778em", "0.408888888889em"][tier]
        case .halfEm: return "0.5em"
        case .em: return "1em"
        case .doubleEm: return "2em"
        case .negativeThinMu, .negativeMediumMu, .negativeThickMu: return nil
        }
    }

    /// Magnitude of a negative space. MathML Core has no signed width, so the
    /// structural policy writes it as a negative inline-start margin on an
    /// empty space (see CoreExporter).
    static func negativeMagnitude(_ intent: ExplicitSpaceIntent, style: MathStyle) -> String? {
        switch intent {
        case .negativeThinMu: return width(.thinMu, style: style)
        case .negativeMediumMu: return width(.mediumMu, style: style)
        case .negativeThickMu: return width(.thickMu, style: style)
        default: return nil
        }
    }
}
