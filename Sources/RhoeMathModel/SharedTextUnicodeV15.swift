import Foundation

/// Bounded, source-preserving text symbols and accent sequences for the shared
/// compiler. Physical glyph selection remains tied to the pinned font owners.
package enum SharedTextUnicodeV15 {
    /// Pinned text symbols selected for direct, independently verified glyphs.
    package static let symbolScalars: Set<UInt32> = [0x00a7, 0x00b6, 0x2020, 0x2021, 0x2026, 0x0131, 0x0237,
        0x00df, 0x00e6, 0x0153, 0x00f8, 0x00c6, 0x0152, 0x00d8, 0x2013, 0x2014,
        0x2018, 0x2019, 0x201c, 0x201d, 0x00b0, 0x00a3, 0x00a5, 0x00ae,
        0x2713, 0x2720, 0x2225, 0x22ee, 0x22c5, 0x00f0]
    package static let amsSymbols: Set<UInt32> = [0x00a5, 0x00ae, 0x2713, 0x2720]
    package static let openTypeMathSymbols: Set<UInt32> = [0x2713, 0x2720, 0x2225, 0x22ee, 0x22c5]
    /// Pinned text-accent glyphs used by the remaining canonical Latin combinations.
    package static let additionalAccentScalars: Set<UInt32> = [0x02c9, 0x02d8, 0x02d9, 0x02dd, 0x02c7, 0x25ef]
    package static func kaTeXRecipe(for scalar: UInt32) -> SharedTextUnicodeV12.Recipe? {
        if let prior = SharedTextUnicodeV12.kaTeXRecipe(for: scalar) { return prior }
        guard let value = UnicodeScalar(scalar) else { return nil }
        let components = Array(String(value).decomposedStringWithCanonicalMapping.unicodeScalars)
        guard components.count == 2,
              ((65...90).contains(components[0].value) || (97...122).contains(components[0].value)) else { return nil }
        let accents: [UInt32: UInt32] = [0x0304: 0x02c9, 0x0306: 0x02d8, 0x0307: 0x02d9, 0x030b: 0x02dd, 0x030c: 0x02c7]
        guard let accent = accents[components[1].value] else { return nil }
        let original = components[0].value
        let base: UInt32 = original == 0x69 ? 0x0131 : original == 0x6a ? 0x0237 : original
        return .init(base: base, accent: accent, placement: .above)
    }
    /// One actual ASCII base with one registered accent; the original sequence stays intact.
    package static func accentCommand(for text: String) -> TextAccentCommand? {
        let values = Array(text.unicodeScalars)
        guard values.count == 2, ((33...126).contains(values[0].value) || symbolScalars.contains(values[0].value)) else { return nil }
        return TextAccentCommand.allCases.first { $0.logicalCombiningScalar == values[1].value }
    }

    package static func kaTeXAccentRecipe(for text: String) -> SharedTextUnicodeV12.Recipe? {
        if let scalar = precomposedScalar(text), let recipe = kaTeXRecipe(for: scalar) { return recipe }
        guard let command = accentCommand(for: text), command != .circled,
              let first = text.unicodeScalars.first else { return nil }
        let value = first.value
        let base: UInt32 = value == 0x69 ? 0x0131 : value == 0x6a ? 0x0237 : value
        return .init(base: base, accent: command.presentationScalar, placement: command == .cedilla ? .below : .above)
    }

    package static func precomposedScalar(_ text: String) -> UInt32? {
        let values = Array(text.unicodeScalars)
        guard values.count == 2, ((65...90).contains(values[0].value) || (97...122).contains(values[0].value)),
              [UInt32(0x0300), 0x0301, 0x0302, 0x0303, 0x0304, 0x0306, 0x0307, 0x0308, 0x030a, 0x030b, 0x030c, 0x0327].contains(values[1].value) else { return nil }
        let composed = text.precomposedStringWithCanonicalMapping
        guard composed.unicodeScalars.count == 1, let scalar = composed.unicodeScalars.first?.value,
              kaTeXRecipe(for: scalar) != nil,
              composed.decomposedStringWithCanonicalMapping.utf8.elementsEqual(text.utf8) else { return nil }
        return scalar
    }
}
