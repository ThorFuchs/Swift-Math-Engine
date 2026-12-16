import Foundation
import CoreText
import SwiftMathDigest
import Darwin
import SwiftMathModel
import SwiftMathNativeContracts

/// A finite Core Text shaping experiment using exactly one verified STIX text
/// face. Its records are observations, not a native-layout admission.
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

    /// Separately selected mixed-text run admits the authored NBSP blank.
    package func shapeTextRun(_ text: String) throws -> Run { try shapeInternal(text, accent: false, allowNBSP: true, expandedUnicode: false) }

    /// V4 finite Unicode repertoire; unsupported scalars are not substituted.
    package func shapeExpandedText(_ text: String) throws -> Run {
        try shapeInternal(text, accent: false, allowNBSP: true, expandedUnicode: true)
    }

    /// Shared selection with an explicit finite precomposed repertoire.
    package func shapeSharedV12Text(_ text: String) throws -> Run {
        try shapeInternal(text, accent: false, allowNBSP: true, expandedUnicode: true, sharedV12: true)
    }

    /// The portable preparer's request: a shared text run, or one letter with
    /// a combining mark, which shapes as an accent.
    package func shapeShared(_ text: String) throws -> SharedTextShapedRun {
        let units = Array(text.utf16)
        let accent = units.count == 2 && (0x0300...0x036f).contains(units[1])
        let run = try shapeInternal(text, accent: accent, allowNBSP: true, expandedUnicode: !accent, sharedV12: !accent)
        return SharedTextShapedRun(face: run.face, glyphs: run.glyphs.map {
            SharedTextShapedGlyph(id: $0.id, utf16Index: $0.utf16Index, x: $0.x, y: $0.y, advance: $0.advance,
                                  inkX: $0.inkX, inkY: $0.inkY, inkWidth: $0.inkWidth, inkHeight: $0.inkHeight)
        }, width: run.width, ascent: Double(CTFontGetAscent(font)), descent: Double(CTFontGetDescent(font)),
           xHeight: Double(CTFontGetXHeight(font)))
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
        let attributed = NSAttributedString(string: text, attributes: [kCTFontAttributeName as NSAttributedString.Key: font])
        let line = CTLineCreateWithAttributedString(attributed)
        let runs = CTLineGetGlyphRuns(line) as NSArray
        var result: [Glyph] = []
        for item in runs {
            guard CFGetTypeID(item as CFTypeRef) == CTRunGetTypeID() else {
                throw ContractError.invalid("Core Text returned a line without glyph runs")
            }
            let run = item as! CTRun // checked: the type ID is CTRun's
            let attributes = CTRunGetAttributes(run) as NSDictionary
            guard let rawFont = attributes[kCTFontAttributeName],
                  CFGetTypeID(rawFont as CFTypeRef) == CTFontGetTypeID() else {
                throw ContractError.invalid("Core Text omitted the selected font")
            }
            let actual = rawFont as! CTFont // checked: the type ID is CTFont's
            guard CTFontCopyPostScriptName(actual) as String == resource.postScriptName,
                  CTFontGetSize(actual) == CTFontGetSize(font), CFEqual(actual, font),
                  !CTRunGetStatus(run).contains(.rightToLeft) else {
                throw ContractError.invalid("Core Text substituted an unselected face or direction")
            }
            let count = CTRunGetGlyphCount(run)
            guard count > 0, result.count + count <= 1024 else { throw ContractError.limitExceeded("Shaped glyph budget") }
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            var advances = [CGSize](repeating: .zero, count: count)
            var indices = [CFIndex](repeating: 0, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
            CTRunGetAdvances(run, CFRange(location: 0, length: 0), &advances)
            CTRunGetStringIndices(run, CFRange(location: 0, length: 0), &indices)
            for i in 0..<count {
                guard glyphs[i] != 0, indices[i] >= 0, indices[i] < units.count,
                      positions[i].x.isFinite, positions[i].y.isFinite, advances[i].width.isFinite else {
                    throw ContractError.invalid("Missing glyph or invalid shaped position")
                }
                var id = glyphs[i]
                let rect = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &id, nil, 1)
                guard !rect.isInfinite else { throw ContractError.invalid("Invalid shaped glyph ink") }
                let ink = rect.isNull ? CGRect.zero : rect
                result.append(.init(id: .init(rawValue: id), utf16Index: indices[i],
                                    x: Double(positions[i].x), y: Double(positions[i].y), advance: Double(advances[i].width),
                                    inkX: Double(ink.minX), inkY: Double(ink.minY), inkWidth: Double(ink.width), inkHeight: Double(ink.height)))
            }
        }
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        guard !result.isEmpty, width.isFinite, width >= 0 else { throw ContractError.invalid("Invalid shaped text width") }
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
