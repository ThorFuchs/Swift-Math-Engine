/// Additive pinned text accents. The source scalar remains the logical text.
public enum SharedTextUnicodeV9 {
    private static let additions: [UInt32: (base: UInt32, accent: UInt32)] = [
        0x00e3: (0x61, 0x02dc), 0x00f1: (0x6e, 0x02dc), 0x00f5: (0x6f, 0x02dc),
        0x00c3: (0x41, 0x02dc), 0x00d1: (0x4e, 0x02dc), 0x00d5: (0x4f, 0x02dc),
        0x00e2: (0x61, 0x02c6), 0x00ea: (0x65, 0x02c6), 0x00f4: (0x6f, 0x02c6), 0x00fb: (0x75, 0x02c6),
        0x00c2: (0x41, 0x02c6), 0x00ca: (0x45, 0x02c6), 0x00d4: (0x4f, 0x02c6), 0x00db: (0x55, 0x02c6),
    ]
    public static let scalars = SharedTextUnicodeV8.scalars.union(additions.keys)
    public static let addedAccentScalars: Set<UInt32> = [0x02dc, 0x02c6]
    public static let accentScalars = SharedTextUnicodeV8.accentScalars.union(addedAccentScalars)
    public static func kaTeXRecipe(for scalar: UInt32) -> (base: UInt32, accent: UInt32)? {
        additions[scalar] ?? SharedTextUnicodeV8.kaTeXRecipe(for: scalar)
    }
}
