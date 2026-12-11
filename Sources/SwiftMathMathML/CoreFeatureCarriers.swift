import Foundation
import SwiftMathModel

/// Closed logical text. W18 stretch use is separately gated by exact selection.
/// Native glyph/path data is deliberately not used to produce these characters.
enum CoreFeatureCarriers {
    static func text(for kind: DecorationKind) -> String? {
        switch kind {
        case .acute: "\u{02ca}"
        case .grave: "\u{02cb}"
        case .ddot: "\u{00a8}"
        case .tilde, .widetilde: "~"
        case .bar: "\u{02c9}"
        case .breve: "\u{02d8}"
        case .check, .widecheck: "\u{02c7}"
        case .hat, .widehat: "^"
        case .vec: "\u{20d7}"
        case .dot: "\u{02d9}"
        case .mathring: "\u{02da}"
        case .doubleAcute: "\u{02dd}"
        case .overline, .underline: "\u{203e}"
        case .overbrace: "\u{23de}"
        case .underbrace: "\u{23df}"
        // Exact src/stretchy.ts stretchyCodePoint at the pinned KaTeX source.
        case .overrightarrow, .underrightarrow: "\u{2192}"
        case .overleftarrow, .underleftarrow: "\u{2190}"
        case .Overrightarrow: "\u{21d2}"
        case .overleftrightarrow, .underleftrightarrow: "\u{2194}"
        case .overgroup: "\u{23e0}"
        case .undergroup: "\u{23e1}"
        // The pinned stretchyCodePoint map has no line-segment entries. Native
        // path intent is valid, but this finite Core policy declares no carrier.
        case .overlinesegment, .underlinesegment: nil
        case .overleftharpoon: "\u{21bc}"
        case .overrightharpoon: "\u{21c0}"
        case .utilde: "~"
        case .overbracket: "\u{23b4}"
        case .underbracket: "\u{23b5}"
        }
    }
}

// Additive custom CSS presentation policy; old text(for:) remains unchanged.
extension CoreFeatureCarriers {
    // Exact selector-only derivation of the separately released 2374-byte W24
    // policy. The immutable v3 literal below remains byte-for-byte unchanged.
    static let presentationW24CSS = presentationCSS.replacingOccurrences(
        of: CoreExporter.presentationRevision, with: CoreExporter.presentationW24Revision)
    // Geometry declarations are identical; the explicit new recipe has its own
    // selector/stylesheet identity and does not change either frozen v3 string.
    static let presentationW25CSS = presentationW24CSS.replacingOccurrences(
        of: CoreExporter.presentationW24Revision, with: CoreExporter.presentationW25Revision)

    // Closed generated selectors: authored strings never become CSS. Rule
    // thickness is an explicit logical recipe, not a measured native metric.
    // Appended only to documents that carry row distances outside the display
    // environments, so every earlier W26 stylesheet stays byte-identical.
    static let presentationW26GapRowsCSS = """
    math[data-rhoe-presentation="W26.M.presentation.v1"] mtable.rhoe-w26-gap-rows > mtr > mtd {
      padding-top: 0;
      padding-bottom: 0;
      vertical-align: baseline;
    }

    """
    // Appended only to documents with a double rule. A CSS double border
    // approximates KaTeX's two 0.04em rules 0.2em apart (\\doublerulesep).
    static let presentationW26DoubleRulesCSS = """
    math[data-rhoe-presentation="W26.M.presentation.v1"] .rhoe-w26-rule-table > mtr > mtd[data-rhoe-rule-top="double"] { border-top: 0.24em double currentColor; }
    math[data-rhoe-presentation="W26.M.presentation.v1"] .rhoe-w26-rule-table > mtr > mtd[data-rhoe-rule-bottom="double"] { border-bottom: 0.24em double currentColor; }
    math[data-rhoe-presentation="W26.M.presentation.v1"] .rhoe-w26-rule-table > mtr > mtd[data-rhoe-rule-left="double"] { border-left: 0.24em double currentColor; }
    math[data-rhoe-presentation="W26.M.presentation.v1"] .rhoe-w26-rule-table > mtr > mtd[data-rhoe-rule-right="double"] { border-right: 0.24em double currentColor; }

    """
    static let presentationW26CSS = presentationW25CSS.replacingOccurrences(
        of: CoreExporter.presentationW25Revision, with: CoreExporter.presentationW26Revision) + """
    math[data-rhoe-presentation="W26.M.presentation.v1"] mtable.rhoe-w26-rule-table {
      border-collapse: separate;
      border-spacing: 0;
    }
    math[data-rhoe-presentation="W26.M.presentation.v1"] .rhoe-w26-rule-table > mtr > mtd[data-rhoe-rule-top="solid"] { border-top: 0.04em solid currentColor; }
    math[data-rhoe-presentation="W26.M.presentation.v1"] .rhoe-w26-rule-table > mtr > mtd[data-rhoe-rule-top="dashed"] { border-top: 0.04em dashed currentColor; }
    math[data-rhoe-presentation="W26.M.presentation.v1"] .rhoe-w26-rule-table > mtr > mtd[data-rhoe-rule-bottom="solid"] { border-bottom: 0.04em solid currentColor; }
    math[data-rhoe-presentation="W26.M.presentation.v1"] .rhoe-w26-rule-table > mtr > mtd[data-rhoe-rule-bottom="dashed"] { border-bottom: 0.04em dashed currentColor; }
    math[data-rhoe-presentation="W26.M.presentation.v1"] .rhoe-w26-rule-table > mtr > mtd[data-rhoe-rule-left="solid"] { border-left: 0.04em solid currentColor; }
    math[data-rhoe-presentation="W26.M.presentation.v1"] .rhoe-w26-rule-table > mtr > mtd[data-rhoe-rule-left="dashed"] { border-left: 0.04em dashed currentColor; }
    math[data-rhoe-presentation="W26.M.presentation.v1"] .rhoe-w26-rule-table > mtr > mtd[data-rhoe-rule-right="solid"] { border-right: 0.04em solid currentColor; }
    math[data-rhoe-presentation="W26.M.presentation.v1"] .rhoe-w26-rule-table > mtr > mtd[data-rhoe-rule-right="dashed"] { border-right: 0.04em dashed currentColor; }
    """ + "\n"

    static func isPresentationSegment(_ kind: DecorationKind) -> Bool {
        kind == .overlinesegment || kind == .underlinesegment
    }
    // The above-accent base is cramped in the pinned builder. Generic mrow
    // does not get mover[accent=true]'s compact shift; under accents inherit.
    static let presentationCSS = """
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment {
      display: inline-block;
      position: relative;
      box-sizing: content-box;
      min-width: 0.888em;
      text-align: center;
      vertical-align: baseline;
    }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment[data-placement="above"] { padding-top: 0.522em; }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment[data-placement="below"] { padding-bottom: 0.522em; }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment > .rhoe-w23-segment-nucleus { display: math; }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment[data-placement="above"] > .rhoe-w23-segment-nucleus { math-shift: compact; }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] [data-rhoe-authored-style] { math-shift: normal; }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment > .rhoe-w23-segment-caps,
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment > .rhoe-w23-segment-shaft {
      display: block;
      position: absolute;
      box-sizing: border-box;
      left: 0;
      width: 100%;
      padding: 0;
      margin: 0;
    }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment > .rhoe-w23-segment-caps {
      height: 0.334em;
      border-left: 0.04em solid currentColor;
      border-right: 0.04em solid currentColor;
    }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment > .rhoe-w23-segment-shaft {
      height: 0;
      border-top: 0.04em solid currentColor;
    }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment[data-placement="above"] > .rhoe-w23-segment-caps { top: 0.094em; }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment[data-placement="above"] > .rhoe-w23-segment-shaft { top: 0.241em; }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment[data-placement="below"] > .rhoe-w23-segment-caps { bottom: 0.094em; }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] .rhoe-w23-segment[data-placement="below"] > .rhoe-w23-segment-shaft { bottom: 0.241em; }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] mtable.rhoe-w23-gap-table {
      border-collapse: separate;
      border-spacing: 0;
    }
    math[data-rhoe-presentation="W23.M12.presentation.v3"] mtable.rhoe-w23-gap-table > mtr > mtd {
      padding: 0;
      vertical-align: baseline;
    }
    """ + "\n"
}
