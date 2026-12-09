/// Finite additions to the shared text candidate. The Unicode scalar remains
/// the logical text and source token; this is only its KaTeX physical recipe.
package enum SharedTextUnicodeV7 {
    package static let scalars: Set<UInt32> = [0x00e9, 0x00fc]

    package static func kaTeXRecipe(for scalar: UInt32) -> (base: UInt32, accent: DecorationKind)? {
        switch scalar {
        case 0x00e9: (0x65, .acute)
        case 0x00fc: (0x75, .ddot)
        default: nil
        }
    }
}
