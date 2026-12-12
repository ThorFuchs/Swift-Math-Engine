/// KaTeX's settings that change the layout rather than the parse
/// (https://katex.org/docs/options). They travel with the notation, as
/// KaTeX's Options carry them from the settings to every builder.
package struct LayoutSettings: Codable, Hashable, Sendable {
    /// units.ts calculateSize: every size from the source is at most this
    /// many ems of the current size; nil leaves sizes unbounded.
    package var maxSize: Double?
    /// buildCommon.ts makeLineSpan and its kin: the least thickness, in ems
    /// of the current size, of fraction bars, the radical's vinculum, over-
    /// and underlines, table rules and box borders.
    package var minRuleThickness: Double
    /// Equation numbers and tags on the left.
    package var leqno: Bool
    /// Displayed formulas flush left instead of centred.
    package var fleqn: Bool

    package init(maxSize: Double? = nil, minRuleThickness: Double = 0, leqno: Bool = false, fleqn: Bool = false) {
        self.maxSize = maxSize; self.minRuleThickness = minRuleThickness; self.leqno = leqno; self.fleqn = fleqn
    }

    package static let standard = LayoutSettings()

    /// calculateSize's cap for a size of `points` where one em is `em` points.
    package func capped(_ points: Double, em: Double) -> Double {
        guard let maxSize else { return points }
        return min(points, maxSize * em)
    }

    /// The thickness of a rule of `points`, at least minRuleThickness ems.
    package func rule(_ points: Double, em: Double) -> Double {
        max(points, minRuleThickness * em)
    }
}

extension NotationDraft {
    /// The draft's layout settings, standard when it carries none.
    package var layout: LayoutSettings { settings ?? .standard }
}
