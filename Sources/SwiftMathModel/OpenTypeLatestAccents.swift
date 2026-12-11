/// Accents of the one living grammar beyond the frozen W25/W26 accent
/// envelope. Each is a combining mark that the pinned math font maps in its
/// own cmap; it is measured with the other physical glyphs when the font is
/// prepared and drawn like the envelope's fixed accents. Nothing here changes
/// the frozen manifests or their hashes.
package enum OpenTypeLatestAccents {
    /// U+030B COMBINING DOUBLE ACUTE ACCENT, for `\H` in math.
    package static let scalars: [UInt32] = [0x030B]
}
