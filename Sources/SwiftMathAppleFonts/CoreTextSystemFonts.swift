import Foundation
import CoreText
import SwiftMathModel
import SwiftMathDigest
import SwiftMathNativeContracts

/// Installed fonts, found with Core Text's font cascade, for text characters
/// that the selected math fonts lack. A font's identity hashes its tables,
/// since a system font's file may not be readable.
package final class CoreTextSystemFonts {
    private struct Key: Hashable { let scalar: UInt32; let style: SystemTextFallback.Style }
    private var glyphs: [Key: SystemTextFallback.Glyph?] = [:]
    private var fonts: [FontID: (resource: FontResource, font: CTFont)] = [:]

    package static let providerRevision = "coretext.system-fallback.v1"

    package init() {}

    /// A fallback that looks characters up in this owner's fonts.
    package var fallback: SystemTextFallback {
        SystemTextFallback { [unowned self] scalar, style in try self.glyph(scalar, style: style) }
    }

    /// Calls `body` with the font at `pointSize`.
    package func withFont(_ id: FontID, pointSize: DrawingPoints, body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        guard let entry = fonts[id] else { throw ContractError.invalid("Unknown system font") }
        let font = CTFontCreateCopyWithAttributes(entry.font, CGFloat(pointSize.value), nil, nil)
        try body(font)
        return try FontUseReceipt(requested: entry.resource, actual: entry.resource, requestedSize: pointSize,
                                  actualSize: DrawingPoints(Double(CTFontGetSize(font))), providerRevision: Self.providerRevision)
    }

    private func glyph(_ scalar: UInt32, style: SystemTextFallback.Style) throws -> SystemTextFallback.Glyph? {
        let key = Key(scalar: scalar, style: style)
        if let known = glyphs[key] { return known }
        var found: SystemTextFallback.Glyph?
        if let character = UnicodeScalar(scalar) {
            let text = String(Character(character)) as CFString
            let font = CTFontCreateForString(Self.base(style), text, CFRange(location: 0, length: CFStringGetLength(text)))
            var units = Array(String(Character(character)).utf16), ids = [CGGlyph](repeating: 0, count: units.count)
            if CTFontGetGlyphsForCharacters(font, &units, &ids, units.count), let id = ids.first, id != 0,
               let resource = try identity(font) {
                let unitsPerEm = Double(CTFontGetUnitsPerEm(font))
                let design = CTFontCreateCopyWithAttributes(font, CGFloat(unitsPerEm), nil, nil)
                var glyph = id
                let advance = CTFontGetAdvancesForGlyphs(design, .horizontal, &glyph, nil, 1)
                let ink = CTFontGetBoundingRectsForGlyphs(design, .default, &glyph, nil, 1)
                let empty = ink.isNull || ink.isEmpty
                found = try SystemTextFallback.Glyph(font: resource, glyph: GlyphID(rawValue: id), advanceEm: advance / unitsPerEm,
                    inkX: empty ? 0 : ink.minX / unitsPerEm, inkY: empty ? 0 : ink.minY / unitsPerEm,
                    inkWidth: empty ? 0 : ink.width / unitsPerEm, inkHeight: empty ? 0 : ink.height / unitsPerEm)
            }
        }
        glyphs[key] = found
        return found
    }

    /// The font's resource, registered on first use.
    private func identity(_ font: CTFont) throws -> FontResource? {
        let name = CTFontCopyPostScriptName(font) as String
        let id = SystemTextFallback.fontID(postScriptName: name, faceIndex: 0)
        if let known = fonts[id] { return known.resource }
        let count = CTFontGetGlyphCount(font), unitsPerEm = CTFontGetUnitsPerEm(font)
        guard !name.isEmpty, count > 0, (16...16_384).contains(unitsPerEm),
              let tags = CTFontCopyAvailableTables(font, []) else { return nil }
        var bytes = Data()
        for index in 0..<CFArrayGetCount(tags) {
            let tag = UInt32(UInt(bitPattern: CFArrayGetValueAtIndex(tags, index)))
            guard let table = CTFontCopyTable(font, tag, []) else { continue }
            withUnsafeBytes(of: tag.bigEndian) { bytes.append(contentsOf: $0) }
            bytes.append(table as Data)
        }
        let resource = try FontResource(id: id, binarySHA256: SHA256Digest(Digest.hex(Digest.sha256(bytes))), faceIndex: 0,
                                        postScriptName: name, glyphCount: UInt32(count), unitsPerEm: UInt16(unitsPerEm))
        fonts[id] = (resource, CTFontCreateCopyWithAttributes(font, 1000, nil, nil))
        return resource
    }

    /// KaTeX's CSS falls back to Times New Roman and then the browser's
    /// serif; the cascade starts from the matching system font.
    private static func base(_ style: SystemTextFallback.Style) -> CTFont {
        let name = switch style.family { case .roman: "Times New Roman"; case .sans: "Helvetica"; case .monospace: "Menlo" }
        let font = CTFontCreateWithName(name as CFString, 1000, nil)
        var traits: CTFontSymbolicTraits = []
        if style.bold { traits.insert(.traitBold) }
        if style.italic { traits.insert(.traitItalic) }
        guard !traits.isEmpty else { return font }
        return CTFontCreateCopyWithSymbolicTraits(font, 1000, nil, traits, traits) ?? font
    }
}

/// A font owner whose display list also uses installed fonts: the system
/// font identities go to the Core Text fallback, the rest to the owner.
package final class SystemFontAccess: NativeFontAccess {
    package let closure: FontClosure
    private let base: any NativeFontAccess
    private let system: CoreTextSystemFonts

    package init(base: any NativeFontAccess, system: CoreTextSystemFonts, closure: FontClosure) {
        self.base = base; self.system = system; self.closure = closure
    }

    package func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
                                  body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        guard closure.fonts.contains(where: { $0.id == id }) else { throw ContractError.invalid("Unknown display-list font") }
        if id.rawValue.hasPrefix(SystemTextFallback.fontIDPrefix) {
            return try system.withFont(id, pointSize: pointSize, body: body)
        }
        return try base.withVerifiedFont(id, pointSize: pointSize, body: body)
    }

    /// The owner closes itself; this wrapper holds nothing to release.
    package func close() throws {}
}
