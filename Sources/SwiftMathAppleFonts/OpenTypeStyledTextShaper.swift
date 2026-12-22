import Foundation
import CoreText
import SwiftMathDigest
import Darwin
import SwiftMathModel
import SwiftMathNativeContracts
import Typography

/// One verified pinned text face, shaped by Swift-Typography (#20, M3), which shapes
/// with Core Text on Apple platforms. Core Text still verifies the face and draws it.
package final class OpenTypeStyledTextShaper {
    package struct Glyph: Sendable {
        package let id: GlyphID
        package let utf16Index: Int
        package let x, y, advance: Double
        package let inkX, inkY, inkWidth, inkHeight: Double
    }
    package struct Run: Sendable {
        package let face: FontResource
        package let text: String
        package let glyphs: [Glyph]
        package let width: Double
    }
    private let owner: pthread_t
    private let font: CTFont
    private let resource: FontResource
    /// The same pinned bytes as a Swift-Typography face.
    private let typography: OutlineFace
    private var closed = false
    private var usingFont = false

    package init(data: Data, face: OpenTypeTextFace, pointSize: Double) throws {
        let expected = try face.resource()
        let hash = Digest.hex(Digest.sha256(data))
        guard hash == expected.binarySHA256.hex, pointSize.isFinite, pointSize > 0, pointSize <= 4096,
              let provider = CGDataProvider(data: data as CFData),
              CGFont(provider) != nil,
              // From the pinned bytes, not by PostScript name: macOS ships STIX Two Text.
              let descriptor = CTFontManagerCreateFontDescriptorFromData(data as CFData) else {
            throw ContractError.invalid("Unverified STIX text face")
        }
        let actual = CTFontCreateWithFontDescriptor(descriptor, pointSize, nil)
        guard CTFontCopyPostScriptName(actual) as String == expected.postScriptName,
              UInt32(CTFontGetGlyphCount(actual)) == expected.glyphCount,
              UInt16(CTFontGetUnitsPerEm(actual)) == expected.unitsPerEm else {
            throw ContractError.invalid("STIX text physical identity mismatch")
        }
        do {
            typography = try OutlineFace(bytes: data, identity: SuppliedFaceIdentity(
                sha256: expected.binarySHA256.hex, faceIndex: expected.faceIndex, postScriptName: expected.postScriptName))
        } catch {
            throw ContractError.invalid("Swift-Typography refused the admitted text face: \(error)")
        }
        self.owner = pthread_self(); self.font = actual; self.resource = expected
    }

    package func shape(_ text: String) throws -> Run { try shapeInternal(text, accent: false, allowNBSP: false, expandedUnicode: false) }

    /// One exact ASCII base and selected combining mark; no general Unicode fallback.
    package func shapeAccent(base: UInt32, command: TextAccentCommand) throws -> Run {
        guard ((65...90).contains(base) || (97...122).contains(base)), base != 105, base != 106,
              let scalar = command.combiningScalar, let mark = UnicodeScalar(scalar),
              let letter = UnicodeScalar(base) else { throw ContractError.invalid("Unselected accent base or mark") }
        return try shapeInternal(String(letter) + String(mark), accent: true, allowNBSP: false, expandedUnicode: false)
    }

    /// Expanded selection maps authored i/j to the pinned dotless text glyph
    /// before positioning an above/below combining mark.
    package func shapeExpandedAccent(base: UInt32, command: TextAccentCommand) throws -> Run {
        guard ((65...90).contains(base) || (97...122).contains(base) || base == 0x0131 || base == 0x0237),
              let scalar = command.combiningScalar, let mark = UnicodeScalar(scalar),
              let letter = UnicodeScalar(base == 105 ? 0x0131 : base == 106 ? 0x0237 : base) else {
            throw ContractError.invalid("Unselected expanded accent")
        }
        return try shapeInternal(String(letter) + String(mark), accent: true, allowNBSP: true, expandedUnicode: false)
    }

    /// The portable preparer's request: a shared text run, or one letter with
    /// a combining mark, which shapes as an accent.
    package func shapeShared(_ text: String) throws -> SharedTextShapedRun {
        let scale = Double(CTFontGetSize(font)) / Double(resource.unitsPerEm)
        let units = Array(text.utf16)
        let accent = units.count == 2 && (0x0300...0x036f).contains(units[1])
        let run = try shapeInternal(text, accent: accent, allowNBSP: true, expandedUnicode: !accent, sharedV12: !accent)
        return SharedTextShapedRun(face: run.face, glyphs: run.glyphs.map {
            SharedTextShapedGlyph(id: $0.id, utf16Index: $0.utf16Index, x: $0.x, y: $0.y, advance: $0.advance,
                                  inkX: $0.inkX, inkY: $0.inkY, inkWidth: $0.inkWidth, inkHeight: $0.inkHeight)
        }, width: run.width, ascent: typography.metrics.ascender * scale, descent: -typography.metrics.descender * scale,
           xHeight: (typography.metrics.xHeight ?? 0) * scale)
    }

    private func shapeInternal(_ text: String, accent: Bool, allowNBSP: Bool, expandedUnicode: Bool, sharedV12: Bool = false) throws -> Run {
        guard pthread_equal(owner, pthread_self()) != 0, !closed, !usingFont else {
            throw ContractError.invalid("Closed or cross-thread STIX shaper")
        }
        let units = Array(text.utf16)
        let allowed = accent ? units.count == 2 && ((0x41...0x7a).contains(units[0]) || (allowNBSP && [0x0131,0x0237].contains(units[0]))) && (0x0300...0x036f).contains(units[1])
            : !units.isEmpty && units.count <= 1024 && units.allSatisfy({ (0x20...0x7e).contains($0) || (allowNBSP && ($0 == 0x00a0 || $0 == 0x00a3)) || (expandedUnicode && [0x00e9, 0x00fc, 0x03b1].contains($0)) || (sharedV12 && (SharedTextUnicodeV12.scalars.contains(UInt32($0)) || KaTeXTextSymbols.scalars.contains(UInt32($0)))) })
        guard allowed else {
            throw ContractError.invalid("Styled shaping is restricted to finite ASCII runs")
        }
        let run: ShapedGlyphRun
        do { run = try typography.shape(text, script: .automatic) } catch {
            throw ContractError.invalid("Swift-Typography could not shape the selected text: \(error)")
        }
        guard !run.glyphs.isEmpty, run.glyphs.count <= 1024 else { throw ContractError.limitExceeded("Shaped glyph budget") }
        let scale = Double(CTFontGetSize(font)) / Double(resource.unitsPerEm)
        var result: [Glyph] = [], penX = 0.0, penY = 0.0
        for shaped in run.glyphs {
            let index = shaped.utf16Range.lowerBound
            guard index >= 0, index < units.count else { throw ContractError.invalid("Missing glyph or invalid shaped position") }
            let outline: GlyphOutline
            do { outline = try typography.outline(glyph: shaped.glyphID) } catch {
                throw ContractError.invalid("Invalid shaped glyph ink: \(error)")
            }
            // Ink as Core Text reports it: the stored `glyf` box for TrueType, the control box for CFF.
            let ink = typography.storedBounds(glyph: shaped.glyphID) ?? outline.controlBounds
                ?? GlyphBounds(minX: 0, minY: 0, maxX: 0, maxY: 0)
            // Points as on Linux (TypographyTextFace): each advance scaled, then summed.
            let advance = shaped.xAdvance * scale
            result.append(.init(id: .init(rawValue: shaped.glyphID), utf16Index: index,
                                x: penX + shaped.xOffset * scale, y: penY + shaped.yOffset * scale, advance: advance,
                                inkX: ink.minX * scale, inkY: ink.minY * scale,
                                inkWidth: (ink.maxX - ink.minX) * scale, inkHeight: (ink.maxY - ink.minY) * scale))
            penX += advance; penY += shaped.yAdvance * scale
        }
        let width = penX
        guard width.isFinite, width >= 0 else { throw ContractError.invalid("Invalid shaped text width") }
        return .init(face: resource, text: text, glyphs: result, width: width)
    }

    /// The native handle remains confined to this callback and owner thread.
    package func withVerifiedFont(pointSize: DrawingPoints, body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        guard pthread_equal(owner, pthread_self()) != 0, !closed, !usingFont, pointSize.value == CTFontGetSize(font) else {
            throw ContractError.invalid("Inactive or mismatched text font")
        }
        let receipt = try FontUseReceipt(requested: resource, actual: resource, requestedSize: pointSize,
                                        actualSize: DrawingPoints(CTFontGetSize(font)), providerRevision: "E26.C.STIX-text-owner.v1")
        usingFont = true
        defer { usingFont = false }
        try body(font)
        return receipt
    }

    /// Exact same verified physical face at a bounded selected math-style size.
    package func withScaledFont(pointSize: DrawingPoints, body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        guard pthread_equal(owner, pthread_self()) != 0, !closed, !usingFont,
              pointSize.value > 0, pointSize.value <= 4096 else { throw ContractError.invalid("Inactive or invalid scaled text font") }
        let scaled = CTFontCreateCopyWithAttributes(font, pointSize.value, nil, nil)
        guard CTFontCopyPostScriptName(scaled) as String == resource.postScriptName,
              CTFontGetSize(scaled) == pointSize.value,
              CFEqual(CTFontCopyGraphicsFont(scaled, nil), CTFontCopyGraphicsFont(font, nil)) else {
            throw ContractError.invalid("Scaled text face differs from verified source")
        }
        let receipt = try FontUseReceipt(requested: resource, actual: resource, requestedSize: pointSize,
                                         actualSize: DrawingPoints(CTFontGetSize(scaled)), providerRevision: "E26.C.STIX-scaled-text-owner.v1")
        usingFont = true; defer { usingFont = false }
        try body(scaled); return receipt
    }

    package func close() throws {
        guard pthread_equal(owner, pthread_self()) != 0, !closed, !usingFont else { throw ContractError.invalid("Invalid STIX shaper close") }
        closed = true
    }
}
