/// Pinned text-mode dotless-i/j recipe. Logical text remains the authored scalar.
public enum SharedTextUnicodeV11 {
    private static let additions: [UInt32: (base: UInt32, accent: UInt32)] = [
        0x00ec: (0x0131, 0x02cb), // ì
        0x00ed: (0x0131, 0x02ca), // í
        0x00ee: (0x0131, 0x02c6), // î
        0x00ef: (0x0131, 0x00a8), // ï
        0x0129: (0x0131, 0x02dc), // ĩ
        0x0135: (0x0237, 0x02c6), // ĵ
    ]
    public static let dotlessScalars: Set<UInt32> = [0x0131, 0x0237]
    public static let scalars = SharedTextUnicodeV10.scalars.union(additions.keys).union(dotlessScalars)
    public static let accentScalars = SharedTextUnicodeV10.accentScalars
    public static func kaTeXRecipe(for scalar: UInt32) -> (base: UInt32, accent: UInt32)? {
        additions[scalar] ?? SharedTextUnicodeV10.kaTeXRecipe(for: scalar)
    }
    /// Pinned Main-Italic hmtx; measured physical advances are not fallback metrics.
    public static func mainItalicPhysicalAdvance(for scalar: UInt32) -> Double? {
        switch scalar { case 0x0131: 0.307; case 0x0237: 0.332; default: nil }
    }
}
