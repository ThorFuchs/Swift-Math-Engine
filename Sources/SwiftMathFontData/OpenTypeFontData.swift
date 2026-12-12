import Foundation
import SwiftMathDigest
import SwiftMathModel

/// Byte-derived, immutable raw font snapshot. Deliberately not Decodable and has no
/// initializer accepting decoded records. This is O0 data, not native preparation.
package struct OpenTypeFontData: Sendable {
    package static let revision = "W17.C.opentype-font-data.v1"
    package let decoderRevision = OpenTypeMathContract.decoderRevision
    package let rawDecoderRevision = OpenTypeMathDecoder.revision
    package let devicePolicy = OpenTypeMathContract.devicePolicy
    package let resource: FontResource
    package let mathSHA256: SwiftMathModel.SHA256Digest
    package let rawMath: OpenTypeRawMathTable
    package let outlineFormat: String
    private let cmap: OpenTypeCmap
    private let hmtx: [UInt8]
    private let horizontalMetrics: Int
    private let typographicXHeightValue: FontDesignUnits?
    private let italics: [UInt16: OpenTypeRawMathValue]
    private let kerns: [UInt16: [String: OpenTypeRawMathKern]]
    /// The revision of the face's errata applied to the typed view, if any.
    package let errataRevision: String?
    /// Corrected extender flags by direction and base glyph (OpenTypeMathErrata).
    let extenderCorrections: [OpenTypeConstructionDirection: [Int: [Bool]]]

    package init(bytes: [UInt8], resource: FontResource, mathSHA256: SwiftMathModel.SHA256Digest,
                limits: OpenTypeDecodeLimits = .init()) throws {
        // Bound before hashing/copying. Native PS/name/configuration is checked again
        // by the Apple owner; the exact file hash is the raw-data identity here.
        guard bytes.count <= OpenTypeDecodeLimits.maximumFontBytes else { throw OpenTypeDecodeFailure.budget("font bytes") }
        guard resource.faceIndex == 0, resource.variations.isEmpty, resource.features.isEmpty else {
            throw OpenTypeDecodeFailure.unsupported("only static face0 with empty variation/feature requests")
        }
        guard Self.digest(bytes) == resource.binarySHA256.hex else { throw OpenTypeDecodeFailure.invalid("font SHA256") }
        let sfnt = try OpenTypeSFNT(bytes: bytes)
        guard sfnt.unitsPerEm == resource.unitsPerEm, sfnt.glyphCount == resource.glyphCount else {
            throw OpenTypeDecodeFailure.invalid("SFNT/resource upem or glyph count")
        }
        guard ["CFF", "glyf"].contains(sfnt.outlineFormat) else {
            throw OpenTypeDecodeFailure.unsupported("static CFF or TrueType outlines required")
        }
        let math = try sfnt.table("MATH")
        guard Self.digest(math) == mathSHA256.hex else { throw OpenTypeDecodeFailure.invalid("MATH SHA256") }
        let decoded = try OpenTypeMathDecoder(table: math, glyphCount: sfnt.glyphCount, limits: limits).decode()
        rawMath = decoded
        (errataRevision, extenderCorrections) = try Self.errata(for: resource, mathSHA256: mathSHA256, raw: decoded)
        // Coverage was checked for uniqueness/order/glyph bounds before these maps.
        // This pays bounded work once; per-request script attachment does not rescan
        // the entire font's correction arrays for every glyph.
        italics = Dictionary(uniqueKeysWithValues: (decoded.glyphInfo?.italics?.records ?? []).map { (UInt16($0.glyph), $0.value) })
        kerns = Dictionary(uniqueKeysWithValues: (decoded.glyphInfo?.kern?.records ?? []).map { (UInt16($0.glyph), $0.corners) })
        cmap = try OpenTypeCmap(bytes: sfnt.table("cmap"), glyphCount: sfnt.glyphCount, limits: limits)
        let hhea = try sfnt.table("hhea"), reader = OpenTypeCheckedReader(bytes: hhea)
        try reader.span(0, 36)
        guard try reader.u32(0) == 0x00010000 else { throw OpenTypeDecodeFailure.unsupported("hhea version") }
        let count = try reader.u16(34)
        try otRequire(count > 0 && count <= sfnt.glyphCount, "hhea numberOfHMetrics")
        let horizontal = try sfnt.table("hmtx")
        try OpenTypeCheckedReader(bytes: horizontal).span(0, otAdd(otMultiply(count, 4), otMultiply(sfnt.glyphCount - count, 2)))
        // Optional byte-derived text metric. Old profiles do not consume this;
        // new native ex units require the actual OS/2 field, never a guessed
        // AccentBaseHeight/system-font replacement. Missing/present zero differ.
        var xHeight: FontDesignUnits?
        if let record = sfnt.tables.first(where:{ $0.tag == "OS/2" }), (88...4096).contains(record.length) {
            let os2 = OpenTypeCheckedReader(bytes:try sfnt.table("OS/2"))
            if (2...5).contains(try os2.u16(0)) { xHeight = try FontDesignUnits(Double(os2.i16(86))) }
        }
        self.resource = resource; self.mathSHA256 = mathSHA256
        outlineFormat = sfnt.outlineFormat; hmtx = horizontal; horizontalMetrics = count
        typographicXHeightValue = xHeight
    }

    /// The pinned face's errata, checked against the raw records they correct.
    /// A changed font or MATH table has no errata; a record that differs from
    /// the one an entry states refuses the font.
    private static func errata(for resource: FontResource, mathSHA256: SwiftMathModel.SHA256Digest,
                               raw: OpenTypeRawMathTable) throws -> (String?, [OpenTypeConstructionDirection: [Int: [Bool]]]) {
        guard let face = OpenTypeMathFace.of(resource), let errata = OpenTypeMathErrata.of(face) else { return (nil, [:]) }
        return try (errata.revision, corrections(errata, resource: resource, mathSHA256: mathSHA256, raw: raw))
    }

    static func corrections(_ errata: OpenTypeMathErrata, resource: FontResource, mathSHA256: SwiftMathModel.SHA256Digest,
                            raw: OpenTypeRawMathTable) throws -> [OpenTypeConstructionDirection: [Int: [Bool]]] {
        guard errata.fontSHA256 == resource.binarySHA256.hex, errata.mathSHA256 == mathSHA256.hex else {
            throw OpenTypeDecodeFailure.invalid("font errata are pinned to another font or MATH table")
        }
        var corrections: [OpenTypeConstructionDirection: [Int: [Bool]]] = [:]
        for entry in errata.extenderFlags {
            let records = entry.direction == .vertical ? raw.variants?.vertical : raw.variants?.horizontal
            guard let parts = records?.first(where: { $0.glyph == entry.baseGlyph })?.assembly?.parts,
                  parts.map({ OpenTypeMathErrata.Part(glyph: $0.glyph, startConnector: $0.startConnector,
                      endConnector: $0.endConnector, fullAdvance: $0.fullAdvance, flags: $0.flags) }) == entry.original,
                  entry.extenders.count == parts.count, entry.extenders.contains(true),
                  corrections[entry.direction]?[entry.baseGlyph] == nil else {
                throw OpenTypeDecodeFailure.invalid("font erratum differs from the shipped record: " + entry.reason)
            }
            corrections[entry.direction, default: [:]][entry.baseGlyph] = entry.extenders
        }
        return corrections
    }

    /// Unicode semantics must come from the admitted B projection, never KaTeX PUA inference.
    package func glyph(for scalar: UInt32) throws -> GlyphID {
        try cmap.glyph(for: scalar)
    }

    /// Exact byte-derived MATH coverage, independent of native preparation.
    package func isExtendedShape(_ glyph: GlyphID) throws -> Bool {
        guard glyph.rawValue > 0, glyph.rawValue < resource.glyphCount else {
            throw OpenTypeDecodeFailure.missing("extended-shape glyph")
        }
        let selected = rawMath.glyphInfo?.extendedShape?.glyphs ?? []
        var low = 0, high = selected.count
        while low < high {
            let middle = low+(high-low)/2
            if selected[middle] < Int(glyph.rawValue) { low = middle+1 } else { high = middle }
        }
        return low < selected.count && selected[low] == Int(glyph.rawValue)
    }

    package enum LengthField: String, Sendable {
        case axisHeight = "AxisHeight"
        case superscriptShiftUp = "SuperscriptShiftUp", superscriptShiftUpCramped = "SuperscriptShiftUpCramped"
        case superscriptBottomMin = "SuperscriptBottomMin", superscriptBaselineDropMax = "SuperscriptBaselineDropMax"
        case subscriptShiftDown = "SubscriptShiftDown", subscriptTopMax = "SubscriptTopMax"
        case subscriptBaselineDropMin = "SubscriptBaselineDropMin", subSuperscriptGapMin = "SubSuperscriptGapMin"
        case superscriptBottomMaxWithSubscript = "SuperscriptBottomMaxWithSubscript", spaceAfterScript = "SpaceAfterScript"
        case fractionNumeratorShiftUp = "FractionNumeratorShiftUp"
        case fractionNumeratorDisplayStyleShiftUp = "FractionNumeratorDisplayStyleShiftUp"
        case fractionDenominatorShiftDown = "FractionDenominatorShiftDown"
        case fractionDenominatorDisplayStyleShiftDown = "FractionDenominatorDisplayStyleShiftDown"
        case fractionNumeratorGapMin = "FractionNumeratorGapMin"
        case fractionNumDisplayStyleGapMin = "FractionNumDisplayStyleGapMin"
        case fractionDenominatorGapMin = "FractionDenominatorGapMin"
        case fractionDenomDisplayStyleGapMin = "FractionDenomDisplayStyleGapMin"
        case fractionRuleThickness = "FractionRuleThickness"
        case stackTopShiftUp = "StackTopShiftUp", stackTopDisplayStyleShiftUp = "StackTopDisplayStyleShiftUp"
        case stackBottomShiftDown = "StackBottomShiftDown", stackBottomDisplayStyleShiftDown = "StackBottomDisplayStyleShiftDown"
        case stackGapMin = "StackGapMin", stackDisplayStyleGapMin = "StackDisplayStyleGapMin"
        case accentBaseHeight = "AccentBaseHeight", flattenedAccentBaseHeight = "FlattenedAccentBaseHeight"
        case overbarVerticalGap = "OverbarVerticalGap", overbarRuleThickness = "OverbarRuleThickness"
        case overbarExtraAscender = "OverbarExtraAscender"
        case underbarVerticalGap = "UnderbarVerticalGap", underbarRuleThickness = "UnderbarRuleThickness"
        case underbarExtraDescender = "UnderbarExtraDescender"
        case radicalVerticalGap = "RadicalVerticalGap"
        case radicalDisplayStyleVerticalGap = "RadicalDisplayStyleVerticalGap"
        case radicalRuleThickness = "RadicalRuleThickness", radicalExtraAscender = "RadicalExtraAscender"
        case radicalKernBeforeDegree = "RadicalKernBeforeDegree", radicalKernAfterDegree = "RadicalKernAfterDegree"
        case upperLimitGapMin = "UpperLimitGapMin", upperLimitBaselineRiseMin = "UpperLimitBaselineRiseMin"
        case lowerLimitGapMin = "LowerLimitGapMin", lowerLimitBaselineDropMin = "LowerLimitBaselineDropMin"
        case stretchStackGapAboveMin = "StretchStackGapAboveMin", stretchStackGapBelowMin = "StretchStackGapBelowMin"
    }
    /// These two wire scalars are unsigned design-unit lengths, not percentages
    /// or MathValueRecords. Keep them on an explicitly different typed route.
    package enum ScalarLengthField: String, Sendable {
        case delimitedSubFormulaMinHeight = "DelimitedSubFormulaMinHeight"
        case displayOperatorMinHeight = "DisplayOperatorMinHeight"
    }
    package enum PercentageField: String, Sendable {
        case script = "ScriptPercentScaleDown", scriptScript = "ScriptScriptPercentScaleDown"
    }
    /// Finite typed execution API. Other decoded fields remain raw inspection data;
    /// a percentage cannot accidentally enter this design-unit length route.
    package func length(_ field: LengthField) throws -> FontDesignUnits {
        guard let record = rawMath.constants.values[field.rawValue] else { throw OpenTypeDecodeFailure.missing(field.rawValue) }
        return try FontDesignUnits(Double(record.value))
    }
    package func scalarLength(_ field: ScalarLengthField) throws -> FontDesignUnits {
        guard let value = rawMath.constants.scalar[field.rawValue] else { throw OpenTypeDecodeFailure.missing(field.rawValue) }
        guard (0...65_535).contains(value) else { throw OpenTypeDecodeFailure.invalid("Unsigned MATH scalar length") }
        return try FontDesignUnits(Double(value))
    }
    /// A zero degree raise is meaningful. Do not apply the old positive script-
    /// size policy or turn this percentage into an em/design-unit length.
    package func radicalDegreeBottomRaisePercentage() throws -> MathPercentage {
        guard let value = rawMath.constants.scalar["RadicalDegreeBottomRaisePercent"], (0...100).contains(value) else {
            throw OpenTypeDecodeFailure.unsupported("Radical degree raise percentage outside 0...100")
        }
        return try MathPercentage(UInt16(value))
    }
    package func percentage(_ field: PercentageField) throws -> MathPercentage {
        guard let value = rawMath.constants.scalar[field.rawValue], (1...100).contains(value) else {
            throw OpenTypeDecodeFailure.unsupported("O1 requires positive script percentage <=100")
        }
        return try MathPercentage(UInt16(value))
    }

    package func advance(of glyph: GlyphID) throws -> FontDesignUnits {
        try requireGlyph(glyph)
        return try FontDesignUnits(Double(OpenTypeCheckedReader(bytes: hmtx).u16(min(Int(glyph.rawValue), horizontalMetrics - 1) * 4)))
    }

    package func leftSideBearing(of glyph: GlyphID) throws -> FontDesignUnits {
        try requireGlyph(glyph)
        let id = Int(glyph.rawValue)
        let offset = id < horizontalMetrics ? id * 4 + 2 : horizontalMetrics * 4 + (id - horizontalMetrics) * 2
        return try FontDesignUnits(Double(OpenTypeCheckedReader(bytes: hmtx).i16(offset)))
    }

    package func italicCorrection(of glyph: GlyphID) throws -> FontDesignUnits? {
        try requireGlyph(glyph)
        return try italics[glyph.rawValue].map { try FontDesignUnits(Double($0.value)) }
    }

    /// Present zero and absent attachment remain distinct. This exposes only an
    /// already decoded MATH value; it neither activates a scalar nor substitutes
    /// a centered/italic attachment when the font has no record.
    package func topAccentAttachment(of glyph: GlyphID) throws -> FontDesignUnits? {
        try requireGlyph(glyph)
        let records = rawMath.glyphInfo?.topAccent?.records ?? []
        var low = 0, high = records.count
        while low < high {
            let middle = low + (high-low)/2
            if records[middle].glyph < Int(glyph.rawValue) { low = middle+1 } else { high = middle }
        }
        guard low < records.count, records[low].glyph == Int(glyph.rawValue) else { return nil }
        return try FontDesignUnits(Double(records[low].value.value))
    }

    /// Raw optional OS/2.sxHeight in this verified font's design units.
    package func typographicXHeight() -> FontDesignUnits? { typographicXHeightValue }

    package enum Corner: String, Sendable { case topRight = "TopRight", topLeft = "TopLeft", bottomRight = "BottomRight", bottomLeft = "BottomLeft" }

    /// Optional absence is retained; present zero is different from absent. At a
    /// correction-height boundary use the next interval, including the last one.
    package func kern(of glyph: GlyphID, corner: Corner, at height: FontDesignUnits) throws -> FontDesignUnits? {
        try requireGlyph(glyph)
        guard let table = kerns[glyph.rawValue]?[corner.rawValue] else { return nil }
        return try Self.kern(table, at: height)
    }

    static func kern(_ table: OpenTypeRawMathKern, at height: FontDesignUnits) throws -> FontDesignUnits {
        guard table.kernValues.count == table.correctionHeights.count + 1 else {
            throw OpenTypeDecodeFailure.invalid("MathKern interval shape")
        }
        var low = 0, high = table.correctionHeights.count
        while low < high {
            let mid = low + (high - low) / 2
            if height.value < Double(table.correctionHeights[mid].value) { high = mid } else { low = mid + 1 }
        }
        return try FontDesignUnits(Double(table.kernValues[low].value))
    }

    package func points(_ length: FontDesignUnits, at size: DrawingPoints) throws -> DrawingPoints {
        try Self.scale(length, at: size, unitsPerEm: resource.unitsPerEm)
    }

    package static func scale(_ length: FontDesignUnits, at size: DrawingPoints, unitsPerEm: UInt16) throws -> DrawingPoints {
        guard size.value > 0 && size.value <= 4096 else { throw OpenTypeDecodeFailure.unsupported("font point size") }
        guard (16...16_384).contains(unitsPerEm) else { throw OpenTypeDecodeFailure.invalid("scale unitsPerEm") }
        let value = length.value * (size.value / Double(unitsPerEm))
        guard value.isFinite, length.value == 0 || value != 0 else { throw OpenTypeDecodeFailure.budget("unrepresentable design-unit scale") }
        return try DrawingPoints(value)
    }

    private func requireGlyph(_ glyph: GlyphID) throws {
        guard glyph.rawValue > 0, glyph.rawValue < resource.glyphCount else { throw OpenTypeDecodeFailure.missing("unprepared or missing glyph") }
    }
    private static func digest(_ bytes: [UInt8]) -> String {
        Digest.hex(Digest.sha256(bytes))
    }
}

/// Single-font Unicode cmap lookup. Format12 is preferred to4; no system lookup,
/// shaping, replacement glyph or secondary-face fallback. Storage and requests bounded.
struct OpenTypeCmap: Sendable {
    private let table: [UInt8]
    private let format: Int
    private let glyphCount: Int
    private let entries: Int

    init(bytes: [UInt8], glyphCount: Int, limits: OpenTypeDecodeLimits) throws {
        let reader = OpenTypeCheckedReader(bytes: bytes)
        try otRequire(try reader.u16(0) == 0, "cmap version")
        let count = try reader.u16(2), budget = try OpenTypeDecodeBudget(limits.entries)
        try otRequire((1...256).contains(count), "cmap encoding count")
        try reader.array(4, count: count, stride: 8, budget: budget)
        var choices: [(rank: Int, offset: Int, format: Int)] = []
        for i in 0..<count {
            let p = 4 + 8 * i, platform = try reader.u16(p), encoding = try reader.u16(p + 2)
            let offset = try reader.u32(p + 4)
            try otRequire(offset >= 4 + 8 * count, "cmap subtable overlaps encoding records")
            let f = try reader.u16(offset)
            let unicode = platform == 0 || (platform == 3 && [1, 10].contains(encoding))
            guard unicode && [4, 12].contains(f) else { continue }
            let rank = (f == 12 ? 0 : 2) + (platform == 3 ? 0 : 1)
            choices.append((rank, offset, f))
        }
        guard let choice = choices.min(by: { ($0.rank, $0.offset) < ($1.rank, $1.offset) }) else {
            throw OpenTypeDecodeFailure.unsupported("Unicode cmap4/12 absent")
        }
        let length: Int
        if choice.format == 12 { length = try reader.u32(choice.offset + 4) }
        else { length = try reader.u16(choice.offset + 2) }
        try reader.span(choice.offset, length)
        let selected = Array(bytes[choice.offset..<(choice.offset + length)]), r = OpenTypeCheckedReader(bytes: selected)
        let n: Int
        if choice.format == 12 {
            try r.span(0, 16); try otRequire(try r.u16(2) == 0, "cmap12 reserved")
            n = try r.u32(12); try r.array(16, count: n, stride: 12, budget: budget)
            var previous = -1
            for i in 0..<n {
                let p = 16 + 12 * i, first = try r.u32(p), last = try r.u32(p + 4), glyph = try r.u32(p + 8)
                try otRequire(first > previous && first <= last && last <= 0x10ffff &&
                    !(first <= 0xdfff && last >= 0xd800), "cmap12 scalar range/order")
                try otRequire(glyph < glyphCount && last - first < glyphCount - glyph, "cmap12 glyph range")
                previous = last
            }
        } else {
            try r.span(0, 16)
            let segBytes = try r.u16(6); try otRequire(segBytes > 0 && segBytes % 2 == 0, "cmap4 segCount")
            n = segBytes / 2; try r.array(14, count: n, stride: 8, budget: budget)
            try r.span(0, 16 + 8 * n); try otRequire(try r.u16(14 + 2 * n) == 0, "cmap4 reserved")
            var previous = -1
            for i in 0..<n {
                let end = try r.u16(14 + 2 * i), start = try r.u16(16 + 2 * n + 2 * i)
                try otRequire(start > previous && start <= end, "cmap4 range/order")
                let offset = try r.u16(16 + 6 * n + 2 * i)
                if offset != 0 {
                    try otRequire(offset % 2 == 0, "cmap4 odd range offset")
                    let first = try otAdd(16 + 6 * n + 2 * i, offset)
                    try otRequire(first >= 16 + 8 * n, "cmap4 glyphs overlap segments")
                    try r.span(first, otMultiply(end - start + 1, 2))
                }
                previous = end
            }
            try otRequire(previous == 0xffff, "cmap4 sentinel")
        }
        table = selected; format = choice.format; self.glyphCount = glyphCount; entries = n
    }

    func glyph(for scalar: UInt32) throws -> GlyphID {
        guard scalar <= 0x10ffff && !(0xd800...0xdfff).contains(scalar) else { throw OpenTypeDecodeFailure.unsupported("non-Unicode scalar") }
        let s = Int(scalar), r = OpenTypeCheckedReader(bytes: table)
        var low = 0, high = entries
        while low < high {
            let mid = low + (high - low) / 2
            let end: Int
            if format == 12 { end = try r.u32(20 + 12 * mid) }
            else { end = try r.u16(14 + 2 * mid) }
            if end < s { low = mid + 1 } else { high = mid }
        }
        guard low < entries else { throw OpenTypeDecodeFailure.missing("Unicode scalar in selected font") }
        let id: Int
        if format == 12 {
            let p = 16 + 12 * low, start = try r.u32(p)
            guard s >= start else { throw OpenTypeDecodeFailure.missing("Unicode scalar in selected font") }
            id = try r.u32(p + 8) + s - start
        } else {
            guard s <= 0xffff, s >= (try r.u16(16 + 2 * entries + 2 * low)) else {
                throw OpenTypeDecodeFailure.missing("Unicode scalar in selected font")
            }
            let delta = try r.i16(16 + 4 * entries + 2 * low), offsetPosition = 16 + 6 * entries + 2 * low
            let offset = try r.u16(offsetPosition)
            if offset == 0 { id = (s + delta) & 0xffff }
            else {
                let start = try r.u16(16 + 2 * entries + 2 * low)
                let raw = try r.u16(offsetPosition + offset + 2 * (s - start))
                id = raw == 0 ? 0 : (raw + delta) & 0xffff
            }
        }
        guard id > 0 && id < glyphCount else { throw OpenTypeDecodeFailure.missing("zero/out-of-range selected glyph") }
        return GlyphID(rawValue: UInt16(id))
    }
}
