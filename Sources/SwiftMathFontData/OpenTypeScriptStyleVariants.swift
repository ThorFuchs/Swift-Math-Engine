import SwiftMathModel

/// The script-style variants (`ssty`) of a few glyphs, read from the GSUB
/// table of the math script's default language. `ssty` is an alternate
/// substitution: the first alternate is for script style, the second, where a
/// font has one, for scriptscript style.
package enum OpenTypeScriptStyleVariants {
    /// The alternates of each of `glyphs` that the font substitutes, in order.
    /// A font without an `ssty` feature in its math script has none.
    package static func alternates(of glyphs: Set<GlyphID>, gsub table: [UInt8], glyphCount: Int,
                                   limits: OpenTypeDecodeLimits = .init()) throws -> [GlyphID: [GlyphID]] {
        guard !glyphs.isEmpty, !table.isEmpty else { return [:] }
        guard table.count <= OpenTypeDecodeLimits.maximumMathBytes else { throw OpenTypeDecodeFailure.budget("GSUB bytes") }
        let r = OpenTypeCheckedReader(bytes: table), budget = try OpenTypeDecodeBudget(limits.entries)
        guard try r.u32(0) == 0x00010000 || r.u32(0) == 0x00010001 else {
            throw OpenTypeDecodeFailure.unsupported("GSUB version")
        }
        let scriptList = try r.required(0, field: 4, minimum: 10)
        let featureList = try r.required(0, field: 6, minimum: 10)
        let lookupList = try r.required(0, field: 8, minimum: 10)
        func tag(_ offset: Int) throws -> String {
            try r.span(offset, 4)
            return String(decoding: table[offset..<offset + 4], as: UTF8.self)
        }
        let scriptCount = try r.u16(scriptList)
        guard scriptCount <= 256 else { throw OpenTypeDecodeFailure.budget("GSUB script count") }
        try r.array(scriptList + 2, count: scriptCount, stride: 6, budget: budget)
        var script: Int?
        for index in 0..<scriptCount where try tag(scriptList + 2 + 6 * index) == "math" {
            script = try r.child(scriptList, field: 6 + 6 * index, minimum: 2 + 6 * scriptCount)
        }
        guard let script, let language = try r.child(script, field: 0, minimum: 4, required: false) else { return [:] }
        let featureCount = try r.u16(featureList), lookupCount = try r.u16(lookupList)
        guard featureCount <= 4096, lookupCount <= 4096 else { throw OpenTypeDecodeFailure.budget("GSUB feature/lookup count") }
        let activeCount = try r.u16(language + 4)
        guard activeCount <= 4096 else { throw OpenTypeDecodeFailure.budget("GSUB default feature count") }
        try r.array(language + 6, count: activeCount, stride: 2, budget: budget)
        var lookups: [Int] = []
        for index in 0..<activeCount {
            let featureIndex = try r.u16(language + 6 + 2 * index)
            try otRequire(featureIndex < featureCount, "GSUB default feature index")
            guard try tag(featureList + 2 + 6 * featureIndex) == "ssty" else { continue }
            let f = try r.required(featureList, field: 6 + 6 * featureIndex, minimum: 2 + 6 * featureCount)
            let count = try r.u16(f + 2)
            guard count <= 64 else { throw OpenTypeDecodeFailure.budget("GSUB ssty lookup count") }
            try r.array(f + 4, count: count, stride: 2, budget: budget)
            for i in 0..<count { lookups.append(try r.u16(f + 4 + 2 * i)) }
        }
        func coverageIndex(_ p: Int, of glyph: Int) throws -> Int? {
            let format = try r.u16(p), count = try r.u16(p + 2)
            guard count <= glyphCount else { throw OpenTypeDecodeFailure.budget("GSUB coverage count") }
            switch format {
            case 1:
                try r.array(p + 4, count: count, stride: 2, budget: budget)
                for i in 0..<count where try r.u16(p + 4 + 2 * i) == glyph { return i }
            case 2:
                try r.array(p + 4, count: count, stride: 6, budget: budget)
                for i in 0..<count {
                    let start = try r.u16(p + 4 + 6 * i), end = try r.u16(p + 6 + 6 * i), ordinal = try r.u16(p + 8 + 6 * i)
                    if (start...max(start, end)).contains(glyph) { return ordinal + glyph - start }
                }
            default: throw OpenTypeDecodeFailure.unsupported("GSUB coverage format")
            }
            return nil
        }
        func checked(_ id: Int) throws -> GlyphID {
            try otRequire(id > 0 && id < glyphCount, "GSUB glyph bound")
            return GlyphID(rawValue: UInt16(id))
        }
        var result: [GlyphID: [GlyphID]] = [:]
        for lookupIndex in lookups {
            try otRequire(lookupIndex < lookupCount, "GSUB lookup index")
            let l = try r.required(lookupList, field: 2 + 2 * lookupIndex, minimum: 2 + 2 * lookupCount)
            let type = try r.u16(l), subtables = try r.u16(l + 4)
            guard type == 1 || type == 3 else { continue }
            guard subtables <= 64 else { throw OpenTypeDecodeFailure.budget("GSUB subtable count") }
            try r.array(l + 6, count: subtables, stride: 2, budget: budget)
            for glyph in glyphs where result[glyph] == nil {
                for j in 0..<subtables {
                    let p = try r.required(l, field: 6 + 2 * j, minimum: 6 + 2 * subtables)
                    let format = try r.u16(p)
                    guard let index = try coverageIndex(r.required(p, field: 2, minimum: 6), of: Int(glyph.rawValue)) else { continue }
                    if type == 1 && format == 1 {
                        result[glyph] = [try checked((Int(glyph.rawValue) + r.i16(p + 4) + 65536) % 65536)]
                    } else if type == 1 && format == 2 {
                        try otRequire(index < (try r.u16(p + 4)), "GSUB substitute index")
                        result[glyph] = [try checked(r.u16(p + 6 + 2 * index))]
                    } else if type == 3 && format == 1 {
                        try otRequire(index < (try r.u16(p + 4)), "GSUB alternate set index")
                        let set = try r.required(p, field: 6 + 2 * index, minimum: 6)
                        let count = try r.u16(set)
                        guard (1...16).contains(count) else { throw OpenTypeDecodeFailure.budget("GSUB alternate count") }
                        try r.array(set + 2, count: count, stride: 2, budget: budget)
                        result[glyph] = try (0..<count).map { try checked(r.u16(set + 2 + 2 * $0)) }
                    } else {
                        throw OpenTypeDecodeFailure.unsupported("GSUB ssty subtable format")
                    }
                    break
                }
            }
        }
        return result
    }
}
