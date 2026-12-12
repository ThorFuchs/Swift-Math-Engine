import Foundation

/// Finite physical/semantic tuple, independent of source spelling and Core markup.
package struct SymbolAtomTuple: Codable, Hashable, Sendable {
    package let text: String
    package let role: AtomRole
    package let atomClass: AtomClass
    package let variant: MathVariant
    package let compatibilityFace: KaTeXAtomFace
    package let coreText: String?
    package init(text: String, role: AtomRole, atomClass: AtomClass,
                variant: MathVariant, compatibilityFace: KaTeXAtomFace, coreText: String? = nil) {
        self.text = text; self.role = role; self.atomClass = atomClass
        self.variant = variant; self.compatibilityFace = compatibilityFace
        self.coreText = coreText
    }
}

/// Explicit W08 extension. Greek-only admission and historical schemas stay closed.
/// The finite additional table is replaced only from reviewed pinned membership.
package enum SymbolAtomContract {
    package static let revision = "W08.SYMBOLS.v1"
    package static let schemaVersion = 3
    package static func admits(text: String, role: AtomRole, atomClass: AtomClass,
                              variant: MathVariant, compatibilityFace: KaTeXAtomFace, coreText: String? = nil) -> Bool {
        (coreText == nil && compatibilityFace.admits(text: text, role: role, atomClass: atomClass, variant: variant))
        || additionalTuples.contains {
            $0.text.utf8.elementsEqual(text.utf8) && $0.role == role && $0.atomClass == atomClass
            && $0.variant == variant && $0.compatibilityFace == compatibilityFace
            && (($0.coreText == nil && coreText == nil)
                || ($0.coreText != nil && coreText != nil && $0.coreText!.utf8.elementsEqual(coreText!.utf8)))
        }
    }
}

extension SymbolAtomContract {
    /// KaTeX symbols (src/symbols.ts) beyond the pinned registry snapshot. The
    /// parser adds their spellings; Core and OpenType admit exactly these tuples.
    package static let katexExtensionTuples: [SymbolAtomTuple] = [
        .init(text: "!", role: .symbol, atomClass: .close, variant: .normal, compatibilityFace: .mainRegular),
        .init(text: "?", role: .symbol, atomClass: .close, variant: .normal, compatibilityFace: .mainRegular),
        // AMS box-drawing corners, which KaTeX's \ulcorner family draws; their
        // logical text is the corner itself, as in KaTeX's MathML.
        .init(text: "\u{250C}", role: .symbol, atomClass: .open, variant: .normal, compatibilityFace: .amsRegular, coreText: "\u{231C}"),
        .init(text: "\u{2510}", role: .symbol, atomClass: .close, variant: .normal, compatibilityFace: .amsRegular, coreText: "\u{231D}"),
        .init(text: "\u{2514}", role: .symbol, atomClass: .open, variant: .normal, compatibilityFace: .amsRegular, coreText: "\u{231E}"),
        .init(text: "\u{2518}", role: .symbol, atomClass: .close, variant: .normal, compatibilityFace: .amsRegular, coreText: "\u{231F}"),
        // \origof and \imageof: KaTeX's Main has no glyph for them.
        .init(text: "\u{22B6}", role: .symbol, atomClass: .relation, variant: .normal, compatibilityFace: .mainRegular),
        .init(text: "\u{22B7}", role: .symbol, atomClass: .relation, variant: .normal, compatibilityFace: .mainRegular),
        // \@not: Main's private-use negation slash; its logical text is the big solidus.
        .init(text: "\u{E020}", role: .symbol, atomClass: .relation, variant: .normal, compatibilityFace: .mainRegular,
              coreText: "\u{29F8}"),
        // ☺, which KaTeX's \char"263a reaches: an unknown character KaTeX keeps as an ordinary symbol.
        .init(text: "\u{263A}", role: .identifier, atomClass: .ordinary, variant: .normal, compatibilityFace: .mainRegular),
    ]
    package static let katexExtensionScalars = Set(katexExtensionTuples.compactMap {
        ($0.coreText ?? $0.text).unicodeScalars.first?.value
    })
}
