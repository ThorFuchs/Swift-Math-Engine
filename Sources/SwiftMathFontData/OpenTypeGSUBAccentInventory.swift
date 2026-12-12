import Foundation
import SwiftMathDigest
import SwiftMathModel

/// Raw, exact-font feature evidence only. This does not select or execute a
/// feature, change a logical scalar, or widen any native preparation closure.
package struct OpenTypeGSUBAccentInventory: Encodable, Sendable {
    package static let revision = "W26.C.raw-GSUB-accent-inventory.v1"
    package enum Feature: String, Encodable, Sendable { case dtls, flac }
    package struct Glyph: Encodable, Sendable {
        package let id: GlyphID
        package let advance, leftSideBearing: FontDesignUnits
        package let italicCorrection, topAccentAttachment: FontDesignUnits?
    }
    package struct Pair: Encodable, Sendable {
        package let source, substitute: Glyph
    }
    package struct Lookup: Encodable, Sendable {
        package let feature: Feature
        package let featureIndex, lookupIndex: Int
        package let requiredInMathDefault: Bool
        package let pairs: [Pair]
    }
    package let producer = Self.revision
    package let stage = "rawByteEvidenceNotFeatureSelectionOrNativePreparation"
    package let font: FontResource
    package let mathSHA256, gsubSHA256: SwiftMathModel.SHA256Digest
    package let lookups: [Lookup]

    package init(bytes: [UInt8], limits: OpenTypeDecodeLimits = .init()) throws {
        let selected = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        // Reuse the existing full hash/identity/MATH validation, not private
        // glyph records or a caller-authored substitution map.
        let data = try OpenTypeFontData(bytes:bytes,resource:selected.font,mathSHA256:selected.mathSHA256,limits:limits)
        let sfnt = try OpenTypeSFNT(bytes:bytes)
        try self.init(data:data,table:sfnt.table("GSUB"),limits:limits)
    }

    /// Reuse the owner's already verified immutable MATH snapshot; do not
    /// decode the full font/MATH twice during actual preparation.
    package init(data: OpenTypeFontData, table: [UInt8], limits: OpenTypeDecodeLimits = .init()) throws {
        guard let face = OpenTypeMathFace.of(data.resource) else {
            throw ContractError.invalid("GSUB inventory requires the exact verified font/MATH")
        }
        let selected = try OpenTypeMathResourceIdentity.packaged(face)
        guard data.resource == selected.font, data.mathSHA256 == selected.mathSHA256,
              data.rawDecoderRevision == OpenTypeMathDecoder.revision else {
            throw ContractError.invalid("GSUB inventory requires the exact verified font/MATH")
        }
        let glyphCount = Int(data.resource.glyphCount)
        guard table.count <= OpenTypeDecodeLimits.maximumMathBytes else { throw OpenTypeDecodeFailure.budget("GSUB bytes") }
        let r = OpenTypeCheckedReader(bytes:table), budget = try OpenTypeDecodeBudget(limits.entries)
        guard try r.u32(0) == 0x00010000 else { throw OpenTypeDecodeFailure.unsupported("GSUB accent inventory version") }
        let scriptList = try r.required(0,field:4,minimum:10)
        let featureList = try r.required(0,field:6,minimum:10)
        let lookupList = try r.required(0,field:8,minimum:10)
        func tag(_ offset: Int) throws -> String {
            try r.span(offset,4)
            let bytes = Array(table[offset..<offset+4])
            try otRequire(bytes.allSatisfy({ (32...126).contains($0) }),"GSUB tag ASCII")
            return String(decoding:bytes,as:UTF8.self)
        }
        let scriptCount = try r.u16(scriptList)
        guard scriptCount <= 256 else { throw OpenTypeDecodeFailure.budget("GSUB script count") }
        try r.array(scriptList+2,count:scriptCount,stride:6,budget:budget)
        var script: Int?
        for index in 0..<scriptCount {
            guard try tag(scriptList+2+6*index) == "math" else { continue }
            try otRequire(script == nil,"Duplicate GSUB math script")
            script = try r.child(scriptList,field:6+6*index,minimum:2+6*scriptCount)
        }
        guard let script else { throw OpenTypeDecodeFailure.missing("GSUB math script") }
        let languageCount = try r.u16(script+2)
        guard languageCount <= 256 else { throw OpenTypeDecodeFailure.budget("GSUB math language count") }
        try r.array(script+4,count:languageCount,stride:6,budget:budget)
        let language = try r.required(script,field:0,minimum:4+6*languageCount)
        try otRequire(try r.u16(language) == 0,"GSUB reserved lookup order")
        let required = try r.u16(language+2), activeCount = try r.u16(language+4)
        guard activeCount <= 4096 else { throw OpenTypeDecodeFailure.budget("GSUB default feature count") }
        try r.array(language+6,count:activeCount,stride:2,budget:budget)
        var active = Set<Int>()
        for index in 0..<activeCount { active.insert(try r.u16(language+6+2*index)) }
        let featureCount = try r.u16(featureList), lookupCount = try r.u16(lookupList)
        guard featureCount <= 4096, lookupCount <= 4096 else { throw OpenTypeDecodeFailure.budget("GSUB feature/lookup count") }
        try r.array(featureList+2,count:featureCount,stride:6,budget:budget)
        try r.array(lookupList+2,count:lookupCount,stride:2,budget:budget)
        try otRequire(active.allSatisfy({ $0 < featureCount }) && (required == 0xffff || required < featureCount),"GSUB default feature index")

        func glyph(_ id: Int) throws -> Glyph {
            try otRequire(id > 0 && id < glyphCount,"GSUB glyph bound")
            let id = GlyphID(rawValue:UInt16(id))
            return try .init(id:id,advance:data.advance(of:id),leftSideBearing:data.leftSideBearing(of:id),
                italicCorrection:data.italicCorrection(of:id),topAccentAttachment:data.topAccentAttachment(of:id))
        }
        func coverage(_ p: Int) throws -> [Int] {
            let format = try r.u16(p), count = try r.u16(p+2)
            guard count <= glyphCount else { throw OpenTypeDecodeFailure.budget("GSUB coverage count") }
            var ids: [Int] = []
            switch format {
            case 1:
                try r.array(p+4,count:count,stride:2,budget:budget)
                for i in 0..<count { ids.append(try r.u16(p+4+2*i)) }
            case 2:
                try r.array(p+4,count:count,stride:6,budget:budget)
                for i in 0..<count {
                    let start = try r.u16(p+4+6*i), end = try r.u16(p+6+6*i), ordinal = try r.u16(p+8+6*i)
                    try otRequire(start <= end && end < glyphCount && ordinal == ids.count,"GSUB coverage range/index")
                    try budget.consume(end-start+1); ids.append(contentsOf:start...end)
                }
            default: throw OpenTypeDecodeFailure.unsupported("GSUB coverage format")
            }
            var previous = -1
            for id in ids {
                try otRequire(id >= 0 && id < glyphCount && id > previous,"GSUB coverage glyph/order")
                previous = id
            }
            return ids
        }
        var result: [Lookup] = [], seenFeatures = Set<String>()
        for featureIndex in 0..<featureCount {
            guard let feature = try Feature(rawValue:tag(featureList+2+6*featureIndex)) else { continue }
            // Records for other scripts (Plex Math lists dtls once per script) are not the math default's.
            guard active.contains(featureIndex) || required == featureIndex else { continue }
            try otRequire(seenFeatures.insert(feature.rawValue).inserted,"Duplicate GSUB accent feature")
            let f = try r.required(featureList,field:6+6*featureIndex,minimum:2+6*featureCount)
            try otRequire(try r.u16(f) == 0,"GSUB accent feature parameters")
            let count = try r.u16(f+2)
            guard (1...64).contains(count) else { throw OpenTypeDecodeFailure.budget("GSUB accent lookup count") }
            try r.array(f+4,count:count,stride:2,budget:budget)
            for i in 0..<count {
                let lookupIndex = try r.u16(f+4+2*i)
                try otRequire(lookupIndex < lookupCount,"GSUB lookup index")
                let l = try r.required(lookupList,field:2+2*lookupIndex,minimum:2+2*lookupCount)
                guard try r.u16(l) == 1, try r.u16(l+2) == 0 else { throw OpenTypeDecodeFailure.unsupported("GSUB requires unflagged SingleSubst") }
                let subtables = try r.u16(l+4)
                guard (1...64).contains(subtables) else { throw OpenTypeDecodeFailure.budget("GSUB subtable count") }
                try r.array(l+6,count:subtables,stride:2,budget:budget)
                var pairs: [Pair] = [], seen = Set<Int>()
                for j in 0..<subtables {
                    let p = try r.required(l,field:6+2*j,minimum:6+2*subtables)
                    let format = try r.u16(p)
                    guard format == 1 || format == 2 else { throw OpenTypeDecodeFailure.unsupported("GSUB SingleSubst format") }
                    let count: Int
                    if format == 2 { count = try r.u16(p+4) } else { count = 0 }
                    let covered = try coverage(r.required(p,field:2,minimum:6+2*count))
                    if format == 2 {
                        try otRequire(count == covered.count,"GSUB substitute count")
                        try r.array(p+6,count:count,stride:2,budget:budget)
                    }
                    guard covered.count <= 4096-pairs.count else { throw OpenTypeDecodeFailure.budget("GSUB accent mappings") }
                    for (ordinal,source) in covered.enumerated() {
                        try otRequire(seen.insert(source).inserted,"Overlapping GSUB accent subtables")
                        let target: Int
                        if format == 1 { target = (source+(try r.i16(p+4))+65536)%65536 }
                        else { target = try r.u16(p+6+2*ordinal) }
                        try budget.consume(1)
                        pairs.append(try .init(source:glyph(source),substitute:glyph(target)))
                    }
                }
                result.append(.init(feature:feature,featureIndex:featureIndex,lookupIndex:lookupIndex,
                    requiredInMathDefault:required == featureIndex,pairs:pairs))
            }
        }
        try otRequire(seenFeatures == face.accentRoles.features,"Missing exact GSUB accent features")
        font = selected.font; mathSHA256 = selected.mathSHA256
        gsubSHA256 = try .init(Digest.hex(Digest.sha256(table)))
        lookups = result
    }
}
