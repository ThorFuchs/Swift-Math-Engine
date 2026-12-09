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
