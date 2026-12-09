/// Pinned, additive ring and cedilla text recipes. The logical token remains
/// the authored scalar; this inventory is not itself an activated profile.
package enum SharedTextUnicodeV12 {
    package enum Placement: Sendable, Equatable {
        case above
        case below
    }

    package struct Recipe: Sendable, Equatable {
        package let base: UInt32
        package let accent: UInt32
        package let placement: Placement
        package init(base: UInt32, accent: UInt32, placement: Placement) {
            self.base = base; self.accent = accent; self.placement = placement
        }
    }

    private static let additions: [UInt32: Recipe] = [
        0x00c5: .init(base: 0x41, accent: 0x02da, placement: .above), // Å
        0x00e5: .init(base: 0x61, accent: 0x02da, placement: .above), // å
        0x016e: .init(base: 0x55, accent: 0x02da, placement: .above), // Ů
        0x016f: .init(base: 0x75, accent: 0x02da, placement: .above), // ů
        0x00c7: .init(base: 0x43, accent: 0x00b8, placement: .below), // Ç
        0x00e7: .init(base: 0x63, accent: 0x00b8, placement: .below), // ç
        0x0122: .init(base: 0x47, accent: 0x00b8, placement: .below), // Ģ
        0x0123: .init(base: 0x67, accent: 0x00b8, placement: .below), // ģ
        0x0136: .init(base: 0x4b, accent: 0x00b8, placement: .below), // Ķ
        0x0137: .init(base: 0x6b, accent: 0x00b8, placement: .below), // ķ
        0x013b: .init(base: 0x4c, accent: 0x00b8, placement: .below), // Ļ
        0x013c: .init(base: 0x6c, accent: 0x00b8, placement: .below), // ļ
        0x0145: .init(base: 0x4e, accent: 0x00b8, placement: .below), // Ņ
        0x0146: .init(base: 0x6e, accent: 0x00b8, placement: .below), // ņ
        0x0156: .init(base: 0x52, accent: 0x00b8, placement: .below), // Ŗ
        0x0157: .init(base: 0x72, accent: 0x00b8, placement: .below), // ŗ
        0x015e: .init(base: 0x53, accent: 0x00b8, placement: .below), // Ş
        0x015f: .init(base: 0x73, accent: 0x00b8, placement: .below), // ş
        0x0162: .init(base: 0x54, accent: 0x00b8, placement: .below), // Ţ
        0x0163: .init(base: 0x74, accent: 0x00b8, placement: .below), // ţ
    ]

    package static let addedScalars = Set(additions.keys)
    package static let scalars = SharedTextUnicodeV11.scalars.union(addedScalars)
    package static let addedAccentScalars: Set<UInt32> = [0x02da, 0x00b8]
    package static let accentScalars = SharedTextUnicodeV11.accentScalars.union(addedAccentScalars)

    package static func kaTeXRecipe(for scalar: UInt32) -> Recipe? {
        if let recipe = additions[scalar] { return recipe }
        guard let prior = SharedTextUnicodeV11.kaTeXRecipe(for: scalar) else { return nil }
        return .init(base: prior.base, accent: prior.accent, placement: .above)
    }
}
