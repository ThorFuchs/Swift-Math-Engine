import Foundation

/// W16 finite semantic intent. Geometry and physical glyph/path recipes remain C-owned.
package enum DecorationKind: String, Codable, Hashable, Sendable, CaseIterable {
    case acute, grave, ddot, tilde, bar, breve, check, hat, vec, dot, mathring
    case widecheck, widehat, widetilde, overline, underline, overbrace, underbrace
    case overrightarrow, overleftarrow, Overrightarrow, overleftrightarrow
    case overgroup, overlinesegment, overleftharpoon, overrightharpoon
    case underleftarrow, underrightarrow, underleftrightarrow, undergroup, underlinesegment, utilde
    case overbracket, underbracket
    /// KaTeX's \H in math: the text accent ˝ over a math body (a strict-mode warning).
    case doubleAcute = "H"

    package var command: String { "\\" + rawValue }
    /// Accents KaTeX 0.19.1 has beyond the frozen feature manifest.
    package var isExtension: Bool { self == .doubleAcute }
    package var placement: DecorationPlacement {
        switch self {
        case .underline, .underbrace, .underleftarrow, .underrightarrow, .underleftrightarrow,
             .undergroup, .underlinesegment, .utilde, .underbracket: .below
        default: .above
        }
    }
    package var recipe: DecorationRecipe {
        switch self {
        case .overline, .underline: .rule
        case .overbrace, .underbrace, .overbracket, .underbracket: .brace
        case .acute, .grave, .ddot, .tilde, .bar, .breve, .check, .hat, .vec, .dot, .mathring, .doubleAcute: .fixedAccent
        default: .stretchAccent
        }
    }
    package var isPrimary: Bool {
        switch self {
        case .acute, .grave, .ddot, .tilde, .bar, .breve, .check, .hat, .vec, .dot, .mathring,
             .widecheck, .widehat, .widetilde, .overline, .underline, .overbrace, .underbrace, .doubleAcute: true
        default: false
        }
    }
}
package enum DecorationPlacement: String, Codable, Hashable, Sendable { case above, below }
package enum DecorationRecipe: String, Codable, Hashable, Sendable { case fixedAccent, stretchAccent, rule, brace }
package enum DecorationNucleus: String, Codable, Hashable, Sendable { case character, composite }
package struct DecorationIntent: Codable, Hashable, Sendable {
    package let kind: DecorationKind
    package let nucleus: DecorationNucleus
    /// Pinned normalized source ordgroup cardinality, before lossy lowering; not measured width.
    package let wideSourceItems: Int?
    package init(kind: DecorationKind, nucleus: DecorationNucleus, wideSourceItems: Int? = nil) {
        self.kind = kind; self.nucleus = nucleus; self.wideSourceItems = wideSourceItems
    }
    package var wideVariant: Int? {
        guard let count = wideSourceItems else { return nil }
        return count <= 1 ? 1 : count <= 3 ? 2 : count <= 5 ? 3 : 4
    }
}

package enum FeatureFractionCommand: String, Codable, Hashable, Sendable, CaseIterable {
    case dfrac, tfrac, binom, dbinom, tbinom, cfrac, genfrac, over, choose, atop, brace, brack, above
    package var command: String { "\\" + rawValue }
    package var isPrimary: Bool { [.dfrac, .tfrac, .binom, .dbinom, .tbinom].contains(self) }
}
package enum FeatureFractionStyle: String, Codable, Hashable, Sendable {
    case inherited, display, text, script, scriptScript
    package var legacyStyle: FractionStyle {
        switch self { case .display: .display; case .text: .text; default: .inherited }
    }
}
package enum FractionThickness: Codable, Hashable, Sendable {
    case defaultRule
    case none
    /// Original unit, signed-zero spelling and source span are retained in thicknessOrigin/source archive.
    case explicit(FeatureLength)
    package var hasBar: Bool {
        switch self { case .none: false; case .defaultRule: true; case .explicit(let length): length.value > 0 }
    }
}
/// Separate W16 dimension vocabulary; the frozen table-authoring units are not broadened.
package enum FeatureLengthUnit: String, Codable, Hashable, Sendable, CaseIterable {
    case pt, mm, cm, `in`, bp, pc, dd, cc, nd, nc, sp, px, em, ex, mu
}
/// A horizontal kern: an authored TeX length (kern.ts), or the width of one of
/// KaTeX's spacing glyphs, in the em of the current style's own size
/// (\nobreakspace is Main's U+00A0, a quarter em wide).
package enum MathKern: Codable, Hashable, Sendable {
    case length(FeatureLength)
    case spacingGlyph(em: Double)
    package var isNegative: Bool {
        switch self { case .length(let l): l.value < 0; case .spacingGlyph(let em): em < 0 }
    }
}
/// KaTeX's rule.ts: \rule[shift]{width}{height}, a filled rectangle.
package struct RuleIntent: Codable, Hashable, Sendable {
    package let width: FeatureLength
    package let height: FeatureLength
    package let shift: FeatureLength?
    package init(width: FeatureLength, height: FeatureLength, shift: FeatureLength?) {
        self.width = width; self.height = height; self.shift = shift
    }
}
package struct FeatureLength: Codable, Hashable, Sendable {
    package let value: Double
    package let unit: FeatureLengthUnit
    package init(value: Double, unit: FeatureLengthUnit) { self.value = value; self.unit = unit }
}
package struct GeneralizedFractionIntent: Codable, Hashable, Sendable {
    package let command: FeatureFractionCommand
    package let style: FeatureFractionStyle
    package let thickness: FractionThickness
    package let thicknessOrigin: NotationOrigin?
    /// IDs from the existing finite delimiter definitions; nil is an absent delimiter.
    package let leftDelimiterID: String?
    package let rightDelimiterID: String?
    /// W18 original ignored/scanned arguments; absent in all historical wire records.
    package let provenance: FractionSourceProvenance?
    package init(command: FeatureFractionCommand, style: FeatureFractionStyle, thickness: FractionThickness,
                thicknessOrigin: NotationOrigin? = nil, leftDelimiterID: String? = nil, rightDelimiterID: String? = nil,
                provenance: FractionSourceProvenance? = nil) {
        self.command = command; self.style = style; self.thickness = thickness; self.thicknessOrigin = thicknessOrigin
        self.leftDelimiterID = leftDelimiterID; self.rightDelimiterID = rightDelimiterID; self.provenance = provenance
    }
    package var isContinued: Bool { command == .cfrac }
}
package enum FeatureTier: String, Codable, Hashable, Sendable { case primary, stretch }
package struct FeatureSelection: Codable, Hashable, Sendable {
    package let registry: RegistryIdentity
    package let tier: FeatureTier
    package init(registry: RegistryIdentity, tier: FeatureTier) { self.registry = registry; self.tier = tier }
    package func admits(_ kind: DecorationKind) -> Bool { tier == .stretch || kind.isPrimary }
    package func admits(_ command: FeatureFractionCommand) -> Bool { tier == .stretch || command.isPrimary }
}

package enum FeatureContract {
    package static let revision = "W16.FEATURES.v1"
    package static let schemaVersion = 8
    package static let maximumStretchParts = 4_096
    package static let maximumPathElements = 65_536
    package static func decorationRecipeID(_ kind: DecorationKind) -> String { "W16.decoration." + kind.rawValue + ".v1" }
    package static func fractionRecipeID(_ command: FeatureFractionCommand) -> String { "W16.fraction." + command.rawValue + ".v1" }

    /// Mirrors the pinned character-box distinction through plain row/group/font boundaries only.
    package static func nucleus(of root: NodeID, nodes: [NodeID: NotationNode]) -> DecorationNucleus {
        var id = root
        for _ in 0..<nodes.count {
            guard let node = nodes[id], node.decorationIntent == nil, node.generalizedFractionIntent == nil,
                  node.spaceIntent == nil, node.operatorIntent == nil, node.fenceIntent == nil,
                  node.delimiterIntent == nil, node.operatorNameAtom == nil,
                  node.mathStyle == nil, node.atomClassOverride == nil, node.glueIntent == nil else { return .composite }
            switch node.kind {
            case .atom: return .character
            case .group(let child): id = child
            case .row(let children): guard children.count == 1 else { return .composite }; id = children[0]
            default: return .composite
            }
        }
        return .composite
    }

    static func validate(_ draft: NotationDraft, budgets: EngineBudgets) throws {
        let selected = draft.atomContractRevision == revision
        let byID = Dictionary(uniqueKeysWithValues: draft.nodes.map { ($0.id, $0) })
        var records = 0, thicknessSpans = 0, thicknessExpansions = 0
        var fractionSourceSpans = 0, fractionSourceExpansions = 0
        for node in draft.nodes {
            guard node.decorationIntent != nil || node.generalizedFractionIntent != nil else { continue }
            guard selected, node.decorationIntent == nil || node.generalizedFractionIntent == nil else {
                throw ContractError.invalid("Feature metadata requires schema8 and one semantic owner")
            }
            guard records < budgets.expansionSteps else { throw ContractError.limitExceeded("feature intent records") }
            records += 1
            guard node.origin.spans.contains(where: { $0.end > $0.start }), node.compatibilityFace == nil,
                  node.coreText == nil, node.fontScope == nil, node.fontRecipe == nil, node.mathStyle == nil,
                  node.atomClassOverride == nil, node.operatorIntent == nil, node.delimiterIntent == nil,
                  node.fenceIntent == nil, node.operatorNameAtom == nil, node.glueIntent == nil, node.spaceIntent == nil else {
                throw ContractError.invalid("Feature node requires source provenance and no conflicting metadata")
            }
            if let decoration = node.decorationIntent {
                guard case .group(let base) = node.kind,
                      node.origin.recipeID == decorationRecipeID(decoration.kind),
                      decoration.nucleus == nucleus(of: base, nodes: byID) else {
                    throw ContractError.invalid("Decoration must own one base with exact recipe and nucleus intent")
                }
                if [.widehat, .widecheck, .widetilde, .utilde].contains(decoration.kind) {
                    guard let items = decoration.wideSourceItems, items >= 0, items <= budgets.tokens else {
                        throw ContractError.invalid("Wide decoration requires bounded source cardinality")
                    }
                } else if decoration.wideSourceItems != nil {
                    throw ContractError.invalid("Unexpected wide decoration source cardinality")
                }
            }
            if let fraction = node.generalizedFractionIntent {
                try validateFractionProvenance(fraction, draft: draft, budgets: budgets,
                    spanWork: &fractionSourceSpans, expansionWork: &fractionSourceExpansions)
                guard case .fraction(_, _, let style, let bar) = node.kind,
                      style == fraction.style.legacyStyle, bar == fraction.thickness.hasBar,
                      node.origin.recipeID == fractionRecipeID(fraction.command) else {
                    throw ContractError.invalid("Generalized fraction body/style/bar/recipe mismatch")
                }
                for id in [fraction.leftDelimiterID, fraction.rightDelimiterID].compactMap({ $0 }) {
                    guard OperatorDelimiterContract.delimiterDefinition(id: id) != nil else {
                        throw ContractError.invalid("Unknown finite fraction delimiter")
                    }
                }
                switch fraction.thickness {
                case .explicit(let length):
                    guard length.value.isFinite, abs(length.value) <= AuthoringContract.maximumLengthMagnitude,
                          let origin = fraction.thicknessOrigin,
                          origin.spans.contains(where: { $0.end > $0.start }),
                          origin.spans.count <= budgets.tokens - thicknessSpans,
                          origin.expansions.count <= budgets.expansionSteps - thicknessExpansions else {
                        throw ContractError.invalid("Explicit fraction thickness needs bounded value and original spelling span")
                    }
                    thicknessSpans += origin.spans.count; thicknessExpansions += origin.expansions.count
                    try draft.sources.validate(origin)
                case .none, .defaultRule:
                    guard fraction.thicknessOrigin == nil else { throw ContractError.invalid("Unexpected fraction thickness origin") }
                }
                switch fraction.command {
                case .dfrac, .tfrac, .binom, .dbinom, .tbinom:
                    let binomial = [.binom, .dbinom, .tbinom].contains(fraction.command)
                    let forced: FeatureFractionStyle = [.dfrac, .dbinom].contains(fraction.command) ? .display
                        : [.tfrac, .tbinom].contains(fraction.command) ? .text : .inherited
                    guard fraction.style == forced, fraction.thickness == (binomial ? .none : .defaultRule),
                          fraction.leftDelimiterID == (binomial ? "(" : nil),
                          fraction.rightDelimiterID == (binomial ? ")" : nil) else {
                        throw ContractError.invalid("Primary fraction variant changed its finite semantics")
                    }
                case .cfrac:
                    guard fraction.style == .display, fraction.thickness == .defaultRule,
                          fraction.leftDelimiterID == nil, fraction.rightDelimiterID == nil else {
                        throw ContractError.invalid("Continued fraction requires distinct display strut policy")
                    }
                case .over, .atop, .choose, .brace, .brack:
                    let left: String? = fraction.command == .choose ? "(" : fraction.command == .brace ? "\\{" : fraction.command == .brack ? "[" : nil
                    let right: String? = fraction.command == .choose ? ")" : fraction.command == .brace ? "\\}" : fraction.command == .brack ? "]" : nil
                    guard fraction.style == .inherited,
                          fraction.thickness == (fraction.command == .over ? .defaultRule : .none),
                          fraction.leftDelimiterID == left, fraction.rightDelimiterID == right else {
                        throw ContractError.invalid("Infix fraction changed its finite rule/style/fence semantics")
                    }
                case .above:
                    guard fraction.style == .inherited, case .explicit = fraction.thickness,
                          fraction.leftDelimiterID == nil, fraction.rightDelimiterID == nil else {
                        throw ContractError.invalid("Above fraction requires explicit original thickness and no fences")
                    }
                case .genfrac: break
                }
            }
        }
    }
}
