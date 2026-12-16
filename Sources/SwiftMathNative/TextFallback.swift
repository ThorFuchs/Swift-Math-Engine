/// What a renderer does with a text character that the selected math fonts
/// don't have, such as `試`, `Ж` or `€` in `\text{…}`.
///
/// KaTeX leaves such characters to the browser, which draws them with an
/// installed font. ``systemFonts`` does the same: Core Text's font cascade on
/// Apple platforms, fontconfig on Linux. The output then depends on the fonts
/// installed where it is drawn. With ``disabled`` the render fails instead,
/// the same everywhere.
public enum TextFallback: Sendable, Hashable {
    /// Draw the character with an installed font that has it.
    case systemFonts
    /// Fail with a missing-glyph diagnostic.
    case disabled
}
