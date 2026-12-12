import SwiftMathModel

package enum OpenTypeStretchFailure: Error, Equatable, Sendable {
    case invalidTarget, unsupportedDirection, invalidConstruction(String)
    case insufficientConstruction, extenderless, nonGrowing, unrepresentable
    case budget(String)
}

/// Callers can lower ceilings, never enlarge the finite production envelope.
package struct OpenTypeStretchLimits: Sendable {
    package static let maximumVariants = 4096
    package static let maximumParts = 1024
    package static let maximumRepeats = 512
    package static let maximumWork = 100_000
    package static let maximumTarget = 1_000_000.0
    package static let standard = Self(standard: ())
    /// parts bounds emitted instances; the raw source sequence has its separate
    /// fixed maximumParts ceiling even when the request has little output left.
    package let parts, repeats, work: Int
    private init(standard: ()) {
        parts = Self.maximumParts; repeats = Self.maximumRepeats; work = Self.maximumWork
    }
    package init(parts: Int = maximumParts, repeats: Int = maximumRepeats, work: Int = maximumWork) throws {
        guard (1...Self.maximumParts).contains(parts), (0...Self.maximumRepeats).contains(repeats),
              (1...Self.maximumWork).contains(work) else { throw OpenTypeStretchFailure.budget("configuration") }
        self.parts = parts; self.repeats = repeats; self.work = work
    }
}

package struct OpenTypePlannedGlyph: Encodable, Sendable {
    package let glyph: GlyphID
    package let sourcePartIndex: Int?
    package let copyIndex: Int
    /// Offset of the part's start in the growth direction; not its ink origin.
    package let offset, fullAdvance: FontDesignUnits
}

/// Encodable for inspection, deliberately not Decodable or publicly constructible.
package struct OpenTypeStretchPlan: Encodable, Sendable {
    package enum Kind: String, Encodable, Sendable { case variant, assembly }
    package let policy: String
    package let constructionKey: OpenTypeConstructionKey
    package let target, extent, minimumExtent, maximumExtent: FontDesignUnits
    package let kind: Kind
    package let variantIndex: Int?
    package let repeatCountPerExtender: Int
    package let glyphs: [OpenTypePlannedGlyph]
    package let overlaps: [FontDesignUnits]
    package let maximumUniformOverlap: FontDesignUnits?
    package let italicCorrection: FontDesignUnits?
    package let workEntries: Int
}

/// Pure FontDU policy. No scaling, semantic lookup, font owner or drawing occurs.
package enum OpenTypeStretchPlanner {
    package static let policy = "W19.C.vertical-stretch.uniform-overlap.v1"
    package static let horizontalPolicy = "W25.C.horizontal-stretch.uniform-overlap.v1"
    /// Explicit finite-variant policy: the returned extent can be less than the
    /// requested target. It never repairs or bypasses an invalid assembly.
    package static let horizontalFiniteVariantPolicy = "RC1.horizontal-stretch.finite-variant.v1"

    package static func plan(construction c: OpenTypeGlyphConstruction, target: FontDesignUnits,
                            limits: OpenTypeStretchLimits = .standard) throws -> OpenTypeStretchPlan {
        try plan(construction:c,target:target,limits:limits,direction:.vertical,policy:policy)
    }

    package static func planHorizontal(construction c: OpenTypeGlyphConstruction, target: FontDesignUnits,
                                      limits: OpenTypeStretchLimits = .standard) throws -> OpenTypeStretchPlan {
        try plan(construction:c,target:target,limits:limits,direction:.horizontal,policy:horizontalPolicy)
    }

    /// For callers that explicitly accept a finite, possibly undersized accent.
    /// When no assembly exists, return the last actual font variant; inspect
    /// `extent` against `target` before treating the result as full coverage.
    /// Invalid assemblies and all resource limits retain their original errors.
    package static func planHorizontalFiniteVariant(construction c: OpenTypeGlyphConstruction, target: FontDesignUnits,
                                                   limits: OpenTypeStretchLimits = .standard) throws -> OpenTypeStretchPlan {
        try plan(construction:c,target:target,limits:limits,direction:.horizontal,
                 policy:horizontalFiniteVariantPolicy,allowFiniteUndersize:true)
    }

    /// Opt-in observation of the same algorithm, preserving its original throw.
    /// Ordinary plan/planHorizontal entry points collect no diagnostic state.
    package static func planObserved(construction c: OpenTypeGlyphConstruction, target: FontDesignUnits,
                                    limits: OpenTypeStretchLimits = .standard,
                                    accounting: inout OpenTypeStretchAccounting?) throws -> OpenTypeStretchPlan {
        try observed(c,target,limits,.vertical,policy,&accounting)
    }

    package static func planHorizontalObserved(construction c: OpenTypeGlyphConstruction, target: FontDesignUnits,
                                              limits: OpenTypeStretchLimits = .standard,
                                              accounting: inout OpenTypeStretchAccounting?) throws -> OpenTypeStretchPlan {
        try observed(c,target,limits,.horizontal,horizontalPolicy,&accounting)
    }

    private static func observed(_ c: OpenTypeGlyphConstruction, _ target: FontDesignUnits,
                                  _ limits: OpenTypeStretchLimits, _ direction: OpenTypeConstructionDirection,
                                  _ policy: String, _ accounting: inout OpenTypeStretchAccounting?) throws -> OpenTypeStretchPlan {
        let counter = OpenTypeStretchCounter(c,target,direction,limits)
        defer { accounting = counter.value }
        do {
            let result = try plan(construction:c,target:target,limits:limits,direction:direction,policy:policy,counter:counter)
            counter.value.phase = "returned"; counter.value.succeeded = true
            return result
        } catch {
            counter.value.failureDescription = String(describing:error)
            throw error
        }
    }

    // The connector/fullAdvance algorithm is direction-independent. Keep one
    // implementation and strict separate entry gates/policy identities.
    private static func plan(construction c: OpenTypeGlyphConstruction, target: FontDesignUnits,
                             limits: OpenTypeStretchLimits, direction: OpenTypeConstructionDirection,
                             policy: String, counter: OpenTypeStretchCounter? = nil,
                             allowFiniteUndersize: Bool = false) throws -> OpenTypeStretchPlan {
        guard c.key.direction == direction else { throw OpenTypeStretchFailure.unsupportedDirection }
        guard target.value.isFinite, target.value >= 0 else { throw OpenTypeStretchFailure.invalidTarget }
        guard target.value <= OpenTypeStretchLimits.maximumTarget else { throw OpenTypeStretchFailure.budget("target") }
        guard c.variants.count <= OpenTypeStretchLimits.maximumVariants else { throw OpenTypeStretchFailure.budget("variants") }
        var work = 0
        func consume(_ count: Int) throws {
            counter?.value.attemptedWorkIncrement = count
            guard count >= 0, count <= limits.work - work else { throw OpenTypeStretchFailure.budget("work") }
            work += count
            counter?.value.workEntries = work; counter?.value.remainingWork = limits.work-work
        }
        func validGlyph(_ glyph: GlyphID) -> Bool { glyph.rawValue > 0 && glyph.rawValue < c.key.font.glyphCount }
        var previous = 0.0
        counter?.value.phase = "variants"
        for (index, v) in c.variants.enumerated() {
            try consume(1)
            guard validGlyph(v.glyph), v.advance.value > 0, v.advance.value >= previous else {
                throw OpenTypeStretchFailure.invalidConstruction("variant glyph/advance/order")
            }
            previous = v.advance.value
            if v.advance.value >= target.value {
                counter?.value.chosenKind = .variant; counter?.value.chosenVariantIndex = index
                counter?.value.candidatePartCount = 1; counter?.value.generatedPartInstances = 1
                counter?.value.remainingParts = limits.parts-1
                return .init(policy: policy, constructionKey: c.key, target: target, extent: v.advance,
                    minimumExtent: v.advance, maximumExtent: v.advance, kind: .variant, variantIndex: index,
                    repeatCountPerExtender: 0,
                    glyphs: [.init(glyph: v.glyph, sourcePartIndex: nil, copyIndex: 0, offset: .zero, fullAdvance: v.advance)],
                    overlaps: [], maximumUniformOverlap: nil, italicCorrection: v.italicCorrection, workEntries: work)
            }
        }
        guard let assembly = c.assembly else {
            if allowFiniteUndersize, let index = c.variants.indices.last {
                let variant = c.variants[index]
                return .init(policy: policy, constructionKey: c.key, target: target, extent: variant.advance,
                    minimumExtent: variant.advance, maximumExtent: variant.advance, kind: .variant, variantIndex: index,
                    repeatCountPerExtender: 0,
                    glyphs: [.init(glyph: variant.glyph, sourcePartIndex: nil, copyIndex: 0, offset: .zero, fullAdvance: variant.advance)],
                    overlaps: [], maximumUniformOverlap: nil, italicCorrection: variant.italicCorrection, workEntries: work)
            }
            throw OpenTypeStretchFailure.insufficientConstruction
        }
        counter?.value.phase = "assemblyValidation"
        counter?.value.sourcePartCount = assembly.parts.count
        guard !assembly.parts.isEmpty else { throw OpenTypeStretchFailure.invalidConstruction("empty assembly") }
        guard assembly.parts.count <= OpenTypeStretchLimits.maximumParts else { throw OpenTypeStretchFailure.budget("source parts") }
        let minimum = c.minimumConnectorOverlap.value
        guard minimum >= 0 else { throw OpenTypeStretchFailure.invalidConstruction("negative overlap") }
        var extenders = 0, extenderSum = 0.0
        for p in assembly.parts {
            try consume(1)
            guard validGlyph(p.glyph), p.fullAdvance.value > 0,
                  p.startConnector.value >= 0, p.endConnector.value >= 0,
                  p.startConnector.value <= p.fullAdvance.value, p.endConnector.value <= p.fullAdvance.value else {
                throw OpenTypeStretchFailure.invalidConstruction("part glyph/advance/connectors")
            }
            if p.isExtender { extenders += 1; extenderSum += p.fullAdvance.value }
        }
        let growth = extenderSum - Double(extenders) * minimum
        counter?.value.sourceExtenderCount = extenders
        // Equal repetitions at every source extender position preserve middle pieces.
        for repeatCount in 0...limits.repeats {
            counter?.value.phase = "assemblySizing"; counter?.value.repeatCount = repeatCount
            // Source-part and repeat ceilings already bound this arithmetic.
            // This is a scalar count, not a second assembly or output allocation.
            counter?.value.candidatePartCount = assembly.parts.count-extenders+extenders*repeatCount
            var count = 0, sum = 0.0, cap = Double.greatestFiniteMagnitude
            var previousPart: OpenTypeGlyphAssemblyPart?
            for (partIndex,p) in assembly.parts.enumerated() {
                try consume(1)
                let copies = p.isExtender ? repeatCount : 1
                counter?.value.scannedPartIndex = partIndex
                counter?.value.countedPartsBeforePart = count; counter?.value.copiesAtPart = copies
                guard copies <= limits.parts - count else { throw OpenTypeStretchFailure.budget("output parts") }
                guard copies > 0 else { continue }
                if let last = previousPart { cap = min(cap, min(last.endConnector.value, p.startConnector.value)) }
                if copies > 1 { cap = min(cap, min(p.endConnector.value, p.startConnector.value)) }
                count += copies; sum += Double(copies) * p.fullAdvance.value
                previousPart = p
            }
            if count == 0 { continue }
            // Skipping extenders can expose a non-joinable adjacency at r=0. It
            // does not invalidate a feasible r=1 sequence. Later joins are stable.
            if count > 1, cap < minimum, repeatCount == 0, extenders > 0 { continue }
            // A joint whose connectors are shorter than MinConnectorOverlap
            // overlaps by its connector length only, as in HarfBuzz and the TeX
            // engines: the font promises no more. IBM Plex Math gives every
            // extender one zero-length connector, and its ink reaches that edge,
            // so the copies abut.
            let floor = count > 1 ? min(minimum, cap) : minimum
            let joints = count - 1
            let upper = sum - Double(joints) * floor
            let lower = joints == 0 ? sum : sum - Double(joints) * cap
            guard upper.isFinite, lower.isFinite, lower > 0, upper >= lower else {
                throw OpenTypeStretchFailure.invalidConstruction("nonpositive assembly extent")
            }
            if upper >= target.value {
                var overlap = joints == 0 ? 0 : min(cap, max(floor, (sum - target.value) / Double(joints)))
                var extent = sum - Double(joints) * overlap
                // Directed rounding, not an epsilon fit: never underfill a target.
                if extent < target.value, joints > 0, overlap.nextDown >= floor {
                    overlap = overlap.nextDown; extent = sum - Double(joints) * overlap
                }
                guard extent.isFinite, extent >= target.value else { throw OpenTypeStretchFailure.unrepresentable }
                counter?.value.phase = "assemblyMaterialization"
                var glyphs: [OpenTypePlannedGlyph] = [], prefix = 0.0
                for (partIndex, p) in assembly.parts.enumerated() {
                    let copies = p.isExtender ? repeatCount : 1
                    for copy in 0..<copies {
                        try consume(1)
                        let offset = prefix - Double(glyphs.count) * overlap
                        glyphs.append(try .init(glyph: p.glyph, sourcePartIndex: partIndex, copyIndex: copy,
                            offset: FontDesignUnits(offset), fullAdvance: p.fullAdvance))
                        counter?.value.generatedPartInstances = glyphs.count
                        counter?.value.remainingParts = limits.parts-glyphs.count
                        prefix += p.fullAdvance.value
                    }
                }
                counter?.value.chosenKind = .assembly
                return try .init(policy: policy, constructionKey: c.key, target: target, extent: FontDesignUnits(extent),
                    minimumExtent: FontDesignUnits(lower), maximumExtent: FontDesignUnits(upper), kind: .assembly,
                    variantIndex: nil, repeatCountPerExtender: repeatCount, glyphs: glyphs,
                    overlaps: Array(repeating: FontDesignUnits(overlap), count: joints),
                    maximumUniformOverlap: joints == 0 ? nil : FontDesignUnits(cap),
                    italicCorrection: assembly.italicCorrection, workEntries: work)
            }
            guard extenders > 0 else { throw OpenTypeStretchFailure.extenderless }
            guard growth > 0 else { throw OpenTypeStretchFailure.nonGrowing }
        }
        throw OpenTypeStretchFailure.budget("repetitions")
    }
}
