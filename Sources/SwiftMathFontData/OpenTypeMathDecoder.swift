// C16 production-owned transfer of reviewed P15 source; no Research target dependency.
// Original: 6f91b574a6e963d6d570ea3d0a3454f7c95066ef:Research/Performance/P15/OpenTypeMath/Prototype/Sources/OpenTypeMathPrototype/MathDecoder.swift
// Original SHA256: 334782e9b193dd7019d470bfe4838b0d29e3dc40f7fee0251769b10018812ed6
import Foundation
import SwiftMathModel

/// OpenType MATH1.0 wire data, not layout. Field vocabulary follows the normative specification.
package final class OpenTypeMathDecoder {
    package static let revision = "W17.C.opentype-raw-decoder.v1"
    package static let valueNames = [
        "MathLeading", "AxisHeight", "AccentBaseHeight", "FlattenedAccentBaseHeight",
        "SubscriptShiftDown", "SubscriptTopMax", "SubscriptBaselineDropMin",
        "SuperscriptShiftUp", "SuperscriptShiftUpCramped", "SuperscriptBottomMin",
        "SuperscriptBaselineDropMax", "SubSuperscriptGapMin", "SuperscriptBottomMaxWithSubscript",
        "SpaceAfterScript", "UpperLimitGapMin", "UpperLimitBaselineRiseMin", "LowerLimitGapMin",
        "LowerLimitBaselineDropMin", "StackTopShiftUp", "StackTopDisplayStyleShiftUp",
        "StackBottomShiftDown", "StackBottomDisplayStyleShiftDown", "StackGapMin", "StackDisplayStyleGapMin",
        "StretchStackTopShiftUp", "StretchStackBottomShiftDown", "StretchStackGapAboveMin", "StretchStackGapBelowMin",
        "FractionNumeratorShiftUp", "FractionNumeratorDisplayStyleShiftUp", "FractionDenominatorShiftDown",
        "FractionDenominatorDisplayStyleShiftDown", "FractionNumeratorGapMin", "FractionNumDisplayStyleGapMin",
        "FractionRuleThickness", "FractionDenominatorGapMin", "FractionDenomDisplayStyleGapMin",
        "SkewedFractionHorizontalGap", "SkewedFractionVerticalGap", "OverbarVerticalGap", "OverbarRuleThickness",
        "OverbarExtraAscender", "UnderbarVerticalGap", "UnderbarRuleThickness", "UnderbarExtraDescender",
        "RadicalVerticalGap", "RadicalDisplayStyleVerticalGap", "RadicalRuleThickness", "RadicalExtraAscender",
        "RadicalKernBeforeDegree", "RadicalKernAfterDegree"
    ]
    private let r: OpenTypeCheckedReader
    private let glyphCount: Int
    private let budget: OpenTypeDecodeBudget
    package init(table: [UInt8], glyphCount: Int, limits: OpenTypeDecodeLimits = .init()) throws {
        guard table.count <= OpenTypeDecodeLimits.maximumMathBytes else { throw OpenTypeDecodeFailure.budget("MATH bytes") }
        try otRequire((1...65535).contains(glyphCount), "glyph count")
        r = OpenTypeCheckedReader(bytes: table); self.glyphCount = glyphCount; budget = try OpenTypeDecodeBudget(limits.entries)
    }
    package func decode() throws -> OpenTypeRawMathTable {
        try r.span(0, 10)
        let major = try r.u16(0), minor = try r.u16(2)
        guard major == 1 && minor == 0 else { throw OpenTypeDecodeFailure.unsupported("MATH version") }
        let c = try r.required(0, field: 4, minimum: 10)
        let g = try r.child(0, field: 6, minimum: 10, required: false)
        let v = try r.child(0, field: 8, minimum: 10, required: false)
        return try .init(version: "1.0", constants: constants(c), glyphInfo: g.map { try glyphInfo($0) },
                         variants: v.map { try variants($0) }, devicePolicy: "decodedRawUnappliedDesignUnits",
                         decoderRevision: Self.revision)
    }
    func glyph(_ id: Int) throws { try otRequire(id >= 0 && id < glyphCount, "glyph ID outside maxp") }
    func coverage(_ p: Int, expected: Int? = nil) throws -> OpenTypeRawCoverage {
        let format = try r.u16(p), count = try r.u16(p + 2)
        var glyphs: [Int] = []
        switch format {
        case 1:
            try r.array(p + 4, count: count, stride: 2, budget: budget)
            var previous = -1
            for i in 0..<count {
                let id = try r.u16(p + 4 + 2 * i)
                try glyph(id); try otRequire(id > previous, "Coverage1 order/duplicate")
                glyphs.append(id); previous = id
            }
        case 2:
            try r.array(p + 4, count: count, stride: 6, budget: budget)
            var previous = -1
            for i in 0..<count {
                let q = p + 4 + 6 * i
                let start = try r.u16(q), end = try r.u16(q + 2), index = try r.u16(q + 4)
                try glyph(start); try glyph(end)
                try otRequire(start <= end && start > previous && index == glyphs.count, "Coverage2 range/order/index")
                try budget.consume(end - start + 1)
                glyphs.append(contentsOf: start...end); previous = end
            }
        default: throw OpenTypeDecodeFailure.unsupported("OpenTypeRawCoverage format \(format)")
        }
        if let expected { try otRequire(glyphs.count == expected, "OpenTypeRawCoverage/record count mismatch") }
        return .init(offset: p, format: format, glyphs: glyphs)
    }
    func device(_ p: Int) throws -> OpenTypeRawDeviceRecord {
        let first = try r.u16(p), last = try r.u16(p + 2), format = try r.u16(p + 4)
        if format == 0x8000 {
            try budget.consume(1)
            return .init(offset: p, format: format, first: first, last: last, packedWords: [], deltas: [])
        }
        guard (1...3).contains(format) else { throw OpenTypeDecodeFailure.unsupported("Device format \(format)") }
        try otRequire(first <= last, "Device ppem range")
        let bits = 1 << format, count = last - first + 1
        let words = (try otMultiply(count, bits) + 15) / 16
        try r.array(p + 6, count: words, stride: 2, budget: budget); try budget.consume(count)
        var packed: [Int] = [], deltas: [Int] = []
        for i in 0..<words { packed.append(try r.u16(p + 6 + 2 * i)) }
        let mask = (1 << bits) - 1
        for i in 0..<count {
            let bit = i * bits, raw = (packed[bit / 16] >> (16 - bits - bit % 16)) & mask
            deltas.append(raw >= (1 << (bits - 1)) ? raw - (1 << bits) : raw)
        }
        if count * bits % 16 != 0 {
            let padding = 16 - count * bits % 16
            try otRequire(((packed.last ?? 0) & ((1 << padding) - 1)) == 0, "Device nonzero padding")
        }
        return .init(offset: p, format: format, first: first, last: last, packedWords: packed, deltas: deltas)
    }
    func value(_ p: Int, parent: Int, minimum: Int) throws -> OpenTypeRawMathValue {
        let raw = try r.i16(p), relative = try r.u16(p + 2)
        let d = try r.child(parent, field: p + 2 - parent, minimum: minimum, required: false)
        return try .init(value: raw, parentOffset: parent, recordOffset: p, deviceRelativeOffset: relative,
                         device: d.map { try device($0) })
    }
    func constants(_ p: Int) throws -> OpenTypeRawConstants {
        let size = 8 + 4 * Self.valueNames.count + 2
        try r.span(p, size); try budget.consume(Self.valueNames.count + 5)
        var scalars = ["ScriptPercentScaleDown": try r.i16(p), "ScriptScriptPercentScaleDown": try r.i16(p + 2),
                       "DelimitedSubFormulaMinHeight": try r.u16(p + 4), "DisplayOperatorMinHeight": try r.u16(p + 6)]
        var values: [String: OpenTypeRawMathValue] = [:]
        for (i, name) in Self.valueNames.enumerated() { values[name] = try value(p + 8 + 4 * i, parent: p, minimum: size) }
        scalars["RadicalDegreeBottomRaisePercent"] = try r.i16(p + size - 2)
        return .init(scalar: scalars, values: values)
    }
    func valueInfo(_ p: Int) throws -> OpenTypeRawValueInfo {
        let count = try r.u16(p + 2), size = 4 + 4 * count
        try r.array(p + 4, count: count, stride: 4, budget: budget)
        let c = try coverage(r.required(p, field: 0, minimum: size), expected: count)
        var result: [OpenTypeRawGlyphValue] = []
        for i in 0..<count {
            result.append(try .init(glyph: c.glyphs[i], value: value(p + 4 + 4 * i, parent: p, minimum: size)))
        }
        return .init(coverage: c, records: result)
    }
    func mathKern(_ p: Int) throws -> OpenTypeRawMathKern {
        let count = try r.u16(p), size = 2 + 4 * (2 * count + 1)
        try r.array(p + 2, count: 2 * count + 1, stride: 4, budget: budget)
        var heights: [OpenTypeRawMathValue] = [], values: [OpenTypeRawMathValue] = []
        for i in 0..<count { heights.append(try value(p + 2 + 4 * i, parent: p, minimum: size)) }
        for i in heights.indices.dropFirst() {
            try otRequire(heights[i - 1].value < heights[i].value, "OpenTypeRawMathKern heights not increasing")
        }
        for i in 0...count { values.append(try value(p + 2 + 4 * count + 4 * i, parent: p, minimum: size)) }
        return .init(offset: p, correctionHeights: heights, kernValues: values)
    }
    func kernInfo(_ p: Int) throws -> OpenTypeRawKernInfo {
        let count = try r.u16(p + 2), size = 4 + 8 * count
        try r.array(p + 4, count: count, stride: 8, budget: budget)
        let c = try coverage(r.required(p, field: 0, minimum: size), expected: count)
        let names = ["TopRight", "TopLeft", "BottomRight", "BottomLeft"]
        var records: [OpenTypeRawGlyphKerns] = []
        for i in 0..<count {
            var corners: [String: OpenTypeRawMathKern] = [:]
            for (j, name) in names.enumerated() {
                if let child = try r.child(p, field: 4 + 8 * i + 2 * j, minimum: size, required: false) {
                    corners[name] = try mathKern(child)
                }
            }
            records.append(.init(glyph: c.glyphs[i], corners: corners))
        }
        return .init(coverage: c, records: records)
    }
    func glyphInfo(_ p: Int) throws -> OpenTypeRawGlyphInfo {
        try r.span(p, 8)
        let i = try r.child(p, field: 0, minimum: 8, required: false), a = try r.child(p, field: 2, minimum: 8, required: false)
        let e = try r.child(p, field: 4, minimum: 8, required: false), k = try r.child(p, field: 6, minimum: 8, required: false)
        return try .init(italics: i.map { try valueInfo($0) }, topAccent: a.map { try valueInfo($0) },
                         extendedShape: e.map { try coverage($0) }, kern: k.map { try kernInfo($0) })
    }
    func assembly(_ p: Int) throws -> OpenTypeRawAssembly {
        let count = try r.u16(p + 4), size = 6 + 10 * count
        guard count <= 1024 else { throw OpenTypeDecodeFailure.budget("assembly parts") }
        try otRequire(count > 0, "empty assembly"); try r.array(p + 6, count: count, stride: 10, budget: budget)
        let italic = try value(p, parent: p, minimum: size)
        var parts: [OpenTypeRawAssemblyPart] = [], geometryWarnings: [Int] = []
        for i in 0..<count {
            let q = p + 6 + 10 * i, id = try r.u16(q), start = try r.u16(q + 2), end = try r.u16(q + 4)
            let advance = try r.u16(q + 6), flags = try r.u16(q + 8)
            try glyph(id)
            try otRequire(flags & ~1 == 0 && advance > 0, "assembly flags/positive advance")
            // Connector/advance relationship is layout feasibility, not a wire offset/count.
            // Preserve exact data and an explicit warning; no assembly layout is admitted.
            if start > advance || end > advance { geometryWarnings.append(i) }
            parts.append(.init(glyph: id, startConnector: start, endConnector: end, fullAdvance: advance, flags: flags))
        }
        return .init(offset: p, italics: italic, parts: parts,
                     connectorExceedsFullAdvanceParts: geometryWarnings, layoutStatus: "notAssessedNotApplied")
    }
    func construction(_ p: Int, glyph id: Int) throws -> OpenTypeRawConstruction {
        let count = try r.u16(p + 2), size = 4 + 4 * count
        try r.array(p + 4, count: count, stride: 4, budget: budget)
        let a = try r.child(p, field: 0, minimum: size, required: false)
        var list: [OpenTypeRawVariant] = [], previous = -1
        for i in 0..<count {
            let g = try r.u16(p + 4 + 4 * i), advance = try r.u16(p + 6 + 4 * i)
            try glyph(g); try otRequire(advance >= previous, "variant advance order")
            list.append(.init(glyph: g, advance: advance)); previous = advance
        }
        return try .init(glyph: id, offset: p, variants: list, assembly: a.map { try assembly($0) })
    }
    func variants(_ p: Int) throws -> OpenTypeRawVariants {
        let overlap = try r.u16(p), vc = try r.u16(p + 6), hc = try r.u16(p + 8), size = 10 + 2 * (vc + hc)
        try r.array(p + 10, count: vc + hc, stride: 2, budget: budget)
        let v = try r.child(p, field: 2, minimum: size, required: vc > 0), h = try r.child(p, field: 4, minimum: size, required: hc > 0)
        let cv = try v.map { try coverage($0, expected: vc) }, ch = try h.map { try coverage($0, expected: hc) }
        let vGlyphs = cv?.glyphs ?? [], hGlyphs = ch?.glyphs ?? []
        try otRequire(vGlyphs.count == vc && hGlyphs.count == hc, "variant coverage count")
        var vertical: [OpenTypeRawConstruction] = [], horizontal: [OpenTypeRawConstruction] = []
        for i in 0..<vc { vertical.append(try construction(r.required(p, field: 10 + 2 * i, minimum: size), glyph: vGlyphs[i])) }
        for i in 0..<hc { horizontal.append(try construction(r.required(p, field: 10 + 2 * vc + 2 * i, minimum: size), glyph: hGlyphs[i])) }
        return .init(minConnectorOverlap: overlap, verticalCoverage: cv, horizontalCoverage: ch, vertical: vertical, horizontal: horizontal)
    }
}
