/// KaTeX's extensible arrows (src/functions/arrow.ts): an arrow stretched
/// under its superscript-style argument and over an optional subscript-style one.
package enum ExtensibleArrow: String, Codable, Hashable, Sendable, CaseIterable {
    case xleftarrow, xrightarrow, xLeftarrow, xRightarrow, xleftrightarrow, xLeftrightarrow
    case xhookleftarrow, xhookrightarrow, xmapsto, xrightharpoondown, xrightharpoonup
    case xleftharpoondown, xleftharpoonup, xrightleftharpoons, xleftrightharpoons, xlongequal
    case xtwoheadrightarrow, xtwoheadleftarrow, xtofrom, xrightleftarrows
    case xrightequilibrium, xleftequilibrium

    package init?(command: String) {
        guard command.hasPrefix("\\") else { return nil }
        self.init(rawValue: String(command.dropFirst()))
    }

    /// stretchy.ts stretchyCodePoint: the MathML operator.
    package var mathMLOperator: String {
        switch self {
        case .xleftarrow: "\u{2190}"
        case .xrightarrow: "\u{2192}"
        case .xleftrightarrow: "\u{2194}"
        case .xRightarrow: "\u{21D2}"
        case .xleftharpoonup: "\u{21BC}"
        case .xrightharpoonup: "\u{21C0}"
        case .xLeftarrow: "\u{21D0}"
        case .xLeftrightarrow: "\u{21D4}"
        case .xhookleftarrow: "\u{21A9}"
        case .xhookrightarrow: "\u{21AA}"
        case .xmapsto: "\u{21A6}"
        case .xrightharpoondown: "\u{21C1}"
        case .xleftharpoondown: "\u{21BD}"
        case .xrightleftharpoons, .xrightequilibrium: "\u{21CC}"
        case .xleftrightharpoons, .xleftequilibrium: "\u{21CB}"
        case .xtwoheadleftarrow: "\u{219E}"
        case .xtwoheadrightarrow: "\u{21A0}"
        case .xlongequal: "="
        case .xtofrom, .xrightleftarrows: "\u{21C4}"
        }
    }
}

/// KaTeX's mclass.ts \overset, \underset and \stackrel: a limits script over
/// an operator-like base, classed as a whole.
package enum StackedScript: String, Codable, Hashable, Sendable {
    case overset, underset, stackrel
    /// \stackrel centres a single-symbol base on the math axis; \overset and
    /// \underset suppress that shift.
    package var shiftsSymbolBase: Bool { self == .stackrel }
}
