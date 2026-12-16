import Foundation
import CFontconfig
import CFreeType
import SwiftMathModel
import SwiftMathDigest

/// Installed fonts, found with fontconfig, for text characters that the
/// selected math fonts lack. Bound to its creating thread like the other
/// FreeType owners; each font file is read and hashed once.
package final class FreeTypeSystemFonts {
    private struct Key: Hashable { let scalar: UInt32; let style: SystemTextFallback.Style }
    private var glyphs: [Key: SystemTextFallback.Glyph?] = [:]
    /// Opened faces by "path#index"; nil for a file that cannot be used.
    private var files: [String: FreeTypeOutlineFont?] = [:]
    private var fonts: [FontID: FreeTypeOutlineFont] = [:]

    package init() {}

    /// A fallback that looks characters up in this owner's fonts.
    package var fallback: SystemTextFallback {
        SystemTextFallback { [unowned self] scalar, style in try self.glyph(scalar, style: style) }
    }

    /// The outline of a glyph from a font this owner found.
    package func outline(_ resource: FontResource, _ size: DrawingPoints, _ glyph: GlyphID) throws -> [PathElement] {
        guard let font = fonts[resource.id] else { throw ContractError.invalid("Unknown system font") }
        return try font.observe(glyph: glyph, pointSize: size).path
    }

    package func close() throws {
        var first: (any Error)?
        for font in fonts.values { do { try font.close() } catch { if first == nil { first = error } } }
        fonts.removeAll(); files.removeAll(); glyphs.removeAll()
        if let first { throw first }
    }

    private func glyph(_ scalar: UInt32, style: SystemTextFallback.Style) throws -> SystemTextFallback.Glyph? {
        let key = Key(scalar: scalar, style: style)
        if let known = glyphs[key] { return known }
        var found: SystemTextFallback.Glyph?
        for (path, index) in Self.candidates(scalar, style: style) {
            guard let font = open(path, index), let id = try? font.glyph(for: scalar),
                  let observed = try? font.observe(glyph: id, pointSize: DrawingPoints(1000)) else { continue }
            found = try SystemTextFallback.Glyph(font: font.resource, glyph: id, advanceEm: observed.advance / Double(font.resource.unitsPerEm),
                inkX: observed.inkX / Double(font.resource.unitsPerEm), inkY: observed.inkY / Double(font.resource.unitsPerEm),
                inkWidth: observed.inkWidth / Double(font.resource.unitsPerEm), inkHeight: observed.inkHeight / Double(font.resource.unitsPerEm))
            break
        }
        glyphs[key] = found
        return found
    }

    /// Opens one face of a font file: scalable, not variable, at most 64 MiB.
    private func open(_ path: String, _ index: UInt32) -> FreeTypeOutlineFont? {
        let key = path + "#" + String(index)
        if let known = files[key] { return known }
        var font: FreeTypeOutlineFont?
        if let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe),
           data.count <= 64 * 1024 * 1024, let identity = Self.identity(data, index) {
            let id = SystemTextFallback.fontID(postScriptName: identity.name, faceIndex: index)
            if let existing = fonts[id] {
                font = existing
            } else if let resource = try? FontResource(id: id, binarySHA256: SHA256Digest(Digest.hex(Digest.sha256(data))),
                                                       faceIndex: index, postScriptName: identity.name,
                                                       glyphCount: identity.glyphs, unitsPerEm: identity.unitsPerEm),
                      let opened = try? FreeTypeOutlineFont(bytes: data, resource: resource) {
                fonts[id] = opened; font = opened
            }
        }
        files[key] = font
        return font
    }

    /// PostScript name, glyph count and units per em of one face.
    private static func identity(_ data: Data, _ index: UInt32) -> (name: String, glyphs: UInt32, unitsPerEm: UInt16)? {
        var library: FT_Library?
        guard FT_Init_FreeType(&library) == 0, let library else { return nil }
        defer { FT_Done_FreeType(library) }
        return data.withUnsafeBytes { raw -> (String, UInt32, UInt16)? in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return nil }
            var face: FT_Face?
            guard FT_New_Memory_Face(library, base, FT_Long(data.count), FT_Long(index), &face) == 0, let face else { return nil }
            defer { FT_Done_Face(face) }
            guard let name = FT_Get_Postscript_Name(face), face.pointee.num_glyphs > 0,
                  (face.pointee.face_flags & FT_Long(FT_FACE_FLAG_SCALABLE)) != 0,
                  (face.pointee.face_flags & FT_Long(FT_FACE_FLAG_MULTIPLE_MASTERS)) == 0 else { return nil }
            return (String(cString: name), UInt32(face.pointee.num_glyphs), face.pointee.units_per_EM)
        }
    }

    /// Font files that have the character, best match for the style first.
    private static func candidates(_ scalar: UInt32, style: SystemTextFallback.Style) -> [(String, UInt32)] {
        guard let pattern = FcPatternCreate() else { return [] }
        defer { FcPatternDestroy(pattern) }
        let family = switch style.family { case .roman: "serif"; case .sans: "sans-serif"; case .monospace: "monospace" }
        _ = FcPatternAddString(pattern, FC_FAMILY, family)
        _ = FcPatternAddInteger(pattern, FC_WEIGHT, style.bold ? Int32(FC_WEIGHT_BOLD) : Int32(FC_WEIGHT_REGULAR))
        _ = FcPatternAddInteger(pattern, FC_SLANT, style.italic ? Int32(FC_SLANT_ITALIC) : Int32(FC_SLANT_ROMAN))
        _ = FcPatternAddBool(pattern, FC_SCALABLE, 1)
        if let charset = FcCharSetCreate() {
            _ = FcCharSetAddChar(charset, scalar)
            _ = FcPatternAddCharSet(pattern, FC_CHARSET, charset)
            FcCharSetDestroy(charset)
        }
        guard FcConfigSubstitute(nil, pattern, FcMatchPattern) != 0 else { return [] }
        FcDefaultSubstitute(pattern)
        var result = FcResultNoMatch
        guard let set = FcFontSort(nil, pattern, 1, nil, &result) else { return [] }
        defer { FcFontSetDestroy(set) }
        var found: [(String, UInt32)] = []
        for i in 0..<Int(set.pointee.nfont) where found.count < 8 {
            guard let font = set.pointee.fonts[i] else { continue }
            var charset: OpaquePointer?
            var file: UnsafeMutablePointer<FcChar8>?
            var index: Int32 = 0
            guard FcPatternGetCharSet(font, FC_CHARSET, 0, &charset) == FcResultMatch,
                  FcCharSetHasChar(charset, scalar) != 0,
                  FcPatternGetString(font, FC_FILE, 0, &file) == FcResultMatch, let file,
                  FcPatternGetInteger(font, FC_INDEX, 0, &index) == FcResultMatch,
                  (0...0xffff).contains(index) else { continue }
            found.append((String(cString: file), UInt32(index)))
        }
        return found
    }
}
