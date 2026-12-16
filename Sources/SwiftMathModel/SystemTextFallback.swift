/// Draws text characters that none of the selected math fonts has, such as
/// CJK, Cyrillic, Hangul or `€`, with a font installed on the system, as a
/// browser does for KaTeX's HTML output.
///
/// A provider looks up one glyph at a time; the layout calls it only for a
/// character it cannot set otherwise, and the display list's closure gains
/// the system fonts that were used. Results differ between systems, so
/// conformance probes and goldens never use a fallback.
package struct SystemTextFallback {
    /// The text style the system font should match.
    package struct Style: Hashable, Sendable {
        package let family: TextStyleIntent.Family
        package let bold: Bool
        package let italic: Bool
        package init(family: TextStyleIntent.Family, bold: Bool, italic: Bool) {
            self.family = family; self.bold = bold; self.italic = italic
        }
    }

    /// One glyph of a system font, measured in em of that font.
    package struct Glyph: Sendable {
        package let font: FontResource
        package let glyph: GlyphID
        package let advanceEm: Double
        package let inkX, inkY, inkWidth, inkHeight: Double
        package init(font: FontResource, glyph: GlyphID, advanceEm: Double,
                     inkX: Double, inkY: Double, inkWidth: Double, inkHeight: Double) throws {
            guard font.id.rawValue.hasPrefix(SystemTextFallback.fontIDPrefix), glyph.rawValue != 0,
                  UInt32(glyph.rawValue) < font.glyphCount,
                  [advanceEm, inkX, inkY, inkWidth, inkHeight].allSatisfy(\.isFinite),
                  advanceEm >= 0, advanceEm <= 4, inkWidth >= 0, inkHeight >= 0 else {
                throw ContractError.invalid("Invalid system fallback glyph")
            }
            self.font = font; self.glyph = glyph; self.advanceEm = advanceEm
            self.inkX = inkX; self.inkY = inkY; self.inkWidth = inkWidth; self.inkHeight = inkHeight
        }
    }

    /// Every system font identity starts with this prefix, so a display list
    /// tells its system fonts apart from the pinned ones.
    package static let fontIDPrefix = "system/"

    private let lookup: (UInt32, Style) throws -> Glyph?
    /// A fallback that asks `lookup` for each missing character; `nil` means
    /// no installed font has it.
    package init(lookup: @escaping (UInt32, Style) throws -> Glyph?) { self.lookup = lookup }

    package func glyph(_ scalar: UInt32, style: Style) throws -> Glyph? { try lookup(scalar, style) }

    /// The font identity of an installed font: its PostScript name and face
    /// index, under ``fontIDPrefix``.
    package static func fontID(postScriptName: String, faceIndex: UInt32) -> FontID {
        .init(rawValue: fontIDPrefix + postScriptName + (faceIndex == 0 ? "" : "#\(faceIndex)"))
    }

    /// `closure` with the system fonts of `used` added.
    package static func closure(_ closure: FontClosure, adding used: [FontResource]) throws -> FontClosure {
        let added = used.filter { font in !closure.fonts.contains { $0.id == font.id } }
        guard !added.isEmpty else { return closure }
        var unique: [FontResource] = []
        for font in added where !unique.contains(where: { $0.id == font.id }) { unique.append(font) }
        return try FontClosure(resolution: closure.resolution, fonts: closure.fonts + unique, stage: closure.stage)
    }
}
