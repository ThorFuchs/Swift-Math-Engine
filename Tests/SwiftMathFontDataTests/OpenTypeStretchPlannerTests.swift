import Foundation
import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources
@testable import SwiftMathFontData

private func constructionData() throws -> OpenTypeFontData {
    let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
    return try .init(bytes: Array(OpenTypeMathResources.mathData(.stixTwo)), resource: identity.font, mathSHA256: identity.mathSHA256)
}

@Test func openTypeConstructionActualSTIXIdentityDirectionAndPhysicalClosure() throws {
    let data = try constructionData()
    // Independent packet/fontTools inventory, not an activated semantic catalogue.
    let bases: [(UInt32, UInt16, Int, Double)] = [
        (40,1064,13,3821),(41,1065,13,3821),(91,1066,13,3822),(93,1067,13,3822),
        (123,1068,13,3822),(125,1069,13,3822),(10216,2492,13,3823),(10217,2497,13,3823),
        (124,1062,1,927),(8214,1063,1,927),(8970,2017,13,3822),(8971,2022,13,3822),
        (8968,2007,13,3822),(8969,2012,13,3822)]
    var physical = Set<GlyphID>()
    for (scalar, expectedBase, count, maximum) in bases {
        let glyph = try data.glyph(for: scalar)
        #expect(glyph.rawValue == expectedBase)
        let candidateC = try data.construction(of: glyph, direction: .vertical)
        let c = try #require(candidateC)
        #expect(c.key.font == data.resource && c.key.mathSHA256 == data.mathSHA256)
        #expect(c.key.baseGlyph == glyph && c.key.direction == .vertical)
        #expect(c.variants.count == count && c.variants.last?.advance.value == maximum)
        #expect(c.minimumConnectorOverlap.value == 100)
        #expect((c.assembly == nil) == [UInt32(10216),10217].contains(scalar))
        physical.insert(glyph); physical.formUnion(c.variants.map(\.glyph))
        physical.formUnion(c.assembly?.parts.map(\.glyph) ?? [])
    }
    #expect(physical.count == 177)
    let ordinary = try data.glyph(for: 0x1d434)
    #expect(try data.construction(of: ordinary, direction: .vertical) == nil)
    #expect(throws: OpenTypeDecodeFailure.missing("construction glyph")) {
        _ = try data.construction(of: GlyphID(rawValue: 0), direction: .vertical)
    }
    #expect(throws: OpenTypeDecodeFailure.missing("construction glyph")) {
        _ = try data.construction(of: GlyphID(rawValue: 6760), direction: .vertical)
    }
}

@Test func openTypeStretchActualVariantsUseExactInclusiveBoundariesAndAngleInsufficiency() throws {
    let data = try constructionData()
    for scalar in [UInt32(40),41,91,93,123,125,10216,10217,124,8214,8970,8971,8968,8969] {
        let candidateC = try data.construction(of: data.glyph(for: scalar), direction: .vertical)
        let c = try #require(candidateC)
        for (index, variant) in c.variants.enumerated() {
            for target in [variant.advance.value.nextDown, variant.advance.value] {
                let plan = try OpenTypeStretchPlanner.plan(construction: c, target: FontDesignUnits(target))
                #expect(plan.kind == .variant && plan.variantIndex == index)
                #expect(plan.extent == variant.advance && plan.glyphs.first?.glyph == variant.glyph)
            }
            if index + 1 < c.variants.count {
                let plan = try OpenTypeStretchPlanner.plan(construction: c, target: FontDesignUnits(variant.advance.value.nextUp))
                #expect(plan.kind == .variant && plan.variantIndex == index + 1)
            }
        }
    }
    let candidateAngle = try data.construction(of: data.glyph(for: 10216), direction: .vertical)
    let angle = try #require(candidateAngle)
    #expect(throws: OpenTypeStretchFailure.insufficientConstruction) {
        _ = try OpenTypeStretchPlanner.plan(construction: angle, target: FontDesignUnits((3823.0).nextUp))
    }
}

@Test func openTypeStretchActualAssembliesPreserveIndependentRepeatOverlapAndOvershootExamples() throws {
    let data = try constructionData()
    // P18 pre-output finite-sum examples at E00bd, before C native coordinates.
    let examples: [(UInt32, Int, Int, Double, Double)] = [
        (40,2,4,250,4300), (123,0,3,248.5,4000), (124,4,5,158.75,4000), (8214,4,5,100,4235)]
    var observed: [OpenTypeStretchPlan] = []
    for (scalar, repeats, count, overlap, extent) in examples {
        let candidateC = try data.construction(of: data.glyph(for: scalar), direction: .vertical)
        let c = try #require(candidateC)
        let p = try OpenTypeStretchPlanner.plan(construction: c, target: FontDesignUnits(4000))
        #expect(p.kind == .assembly && p.repeatCountPerExtender == repeats && p.glyphs.count == count)
        #expect(p.overlaps.count == count - 1 && p.overlaps.allSatisfy { $0.value == overlap })
        #expect(p.extent.value == extent)
        #expect(p.glyphs.last!.offset.value + p.glyphs.last!.fullAdvance.value == extent)
        observed.append(p)
    }
    let candidateBrace = try data.construction(of: data.glyph(for: 123), direction: .vertical)
    let brace = try #require(candidateBrace)
    let tall = try OpenTypeStretchPlanner.plan(construction: brace, target: FontDesignUnits(7000))
    #expect(tall.repeatCountPerExtender == 2)
    #expect(tall.glyphs.map(\.sourcePartIndex) == [0,1,1,2,3,3,4])
    #expect(tall.glyphs.map(\.copyIndex) == [0,0,1,0,0,1,0])
    #expect(tall.extent.value == 7000)
    observed.append(tall)
    if let folder = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/opentype-stretch" }) {
        let url = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        let file = url.appendingPathComponent("actual-production-planner-examples.json")
        guard !FileManager.default.fileExists(atPath:file.path) else { throw ContractError.invalid("Preserve earlier planner observations; use a fresh invocation directory") }
        try encoder.encode(observed).write(to: file, options: .atomic)
    }
}

private func syntheticConstruction(parts: [(Double,Double,Double,Bool)], minimum: Double = 100,
                                   direction: OpenTypeConstructionDirection = .vertical) throws -> OpenTypeGlyphConstruction {
    let resource = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
    return try .init(key: .init(font: resource.font, mathSHA256: resource.mathSHA256,
        baseGlyph: GlyphID(rawValue: 1), direction: direction), minimumConnectorOverlap: FontDesignUnits(minimum), variants: [],
        assembly: .init(italicCorrection: .zero, parts: parts.enumerated().map { index, p in
            try .init(glyph: GlyphID(rawValue: UInt16(index+1)), startConnector: FontDesignUnits(p.0),
                endConnector: FontDesignUnits(p.1), fullAdvance: FontDesignUnits(p.2), isExtender: p.3)
        }))
}

@Test func openTypeStretchMalformedUnusedAndUsedConnectorsHaveDifferentOutcomes() throws {
    let unusedZero = try syntheticConstruction(parts: [(0,250,1000,false),(250,0,1000,false)])
    let p = try OpenTypeStretchPlanner.plan(construction: unusedZero, target: FontDesignUnits(1600))
    #expect(p.extent.value == 1750 && p.overlaps.first?.value == 250)
    // A joint shorter than MinConnectorOverlap overlaps by its connector only.
    let shortJoint = try syntheticConstruction(parts: [(0,50,1000,false),(250,0,1000,false)])
    let short = try OpenTypeStretchPlanner.plan(construction: shortJoint, target: FontDesignUnits(1600))
    #expect(short.extent.value == 1950 && short.overlaps.map(\.value) == [50])
    // Zero-length connectors between repeated extenders abut.
    let abutting = try syntheticConstruction(parts: [(0,630,630,true),(370,0,630,false)], minimum: 50)
    let abut = try OpenTypeStretchPlanner.plan(construction: abutting, target: FontDesignUnits(2000))
    #expect(abut.kind == .assembly && abut.extent.value >= 2000)
    #expect(abut.overlaps.allSatisfy { $0.value == 0 })
    let oversized = try syntheticConstruction(parts: [(0,1200,1000,false)])
    #expect(throws: OpenTypeStretchFailure.invalidConstruction("part glyph/advance/connectors")) {
        _ = try OpenTypeStretchPlanner.plan(construction: oversized, target: FontDesignUnits(1000))
    }
    // r0 removes slot1 and is too short; r1 retains the original slot order.
    let skip = try syntheticConstruction(parts: [(0,100,500,false),(100,200,500,true),(200,0,500,false)], minimum: 100)
    #expect(try OpenTypeStretchPlanner.plan(construction: skip, target: FontDesignUnits(1100)).repeatCountPerExtender == 1)
}

@Test func openTypeStretchAssemblyUpperThresholdIsInclusiveAndNextUpAddsBalancedExtenders() throws {
    let data = try constructionData()
    let candidateBrace = try data.construction(of: data.glyph(for: 123), direction: .vertical)
    let brace = try #require(candidateBrace)
    for target in [(4297.0).nextDown,4297] {
        let p = try OpenTypeStretchPlanner.plan(construction: brace, target: FontDesignUnits(target))
        #expect(p.repeatCountPerExtender == 0 && p.glyphs.count == 3)
        #expect(p.extent.value >= target)
    }
    let next = try OpenTypeStretchPlanner.plan(construction: brace, target: FontDesignUnits((4297.0).nextUp))
    #expect(next.repeatCountPerExtender == 1 && next.glyphs.map(\.sourcePartIndex) == [0,1,2,3,4])
    #expect(next.extent.value == 4499)
}

@Test func openTypeStretchEmptyExtenderlessNonGrowingDirectionAndTargetBoundaries() throws {
    let empty = try syntheticConstruction(parts: [])
    #expect(throws: OpenTypeStretchFailure.invalidConstruction("empty assembly")) {
        _ = try OpenTypeStretchPlanner.plan(construction: empty, target: .zero)
    }
    let fixed = try syntheticConstruction(parts: [(0,0,500,false)])
    #expect(try OpenTypeStretchPlanner.plan(construction: fixed, target: .zero).extent.value == 500)
    #expect(throws: OpenTypeStretchFailure.extenderless) {
        _ = try OpenTypeStretchPlanner.plan(construction: fixed, target: FontDesignUnits(501))
    }
    let stagnant = try syntheticConstruction(parts: [(100,100,100,true)])
    #expect(throws: OpenTypeStretchFailure.nonGrowing) {
        _ = try OpenTypeStretchPlanner.plan(construction: stagnant, target: FontDesignUnits(101))
    }
    #expect(throws: OpenTypeStretchFailure.invalidTarget) {
        _ = try OpenTypeStretchPlanner.plan(construction: fixed, target: FontDesignUnits(-1))
    }
    #expect(throws: OpenTypeStretchFailure.budget("target")) {
        _ = try OpenTypeStretchPlanner.plan(construction: fixed, target: FontDesignUnits(1_000_001))
    }
    let horizontal = try syntheticConstruction(parts: [(0,0,500,false)], direction: .horizontal)
    #expect(throws: OpenTypeStretchFailure.unsupportedDirection) {
        _ = try OpenTypeStretchPlanner.plan(construction: horizontal, target: .zero)
    }
}

@Test func openTypeStretchBudgetsFailBeforeExpandedOutputAndCannotBeRaised() throws {
    let data = try constructionData()
    let candidateC = try data.construction(of: data.glyph(for: 40), direction: .vertical)
    let c = try #require(candidateC)
    #expect(throws: OpenTypeStretchFailure.budget("output parts")) {
        _ = try OpenTypeStretchPlanner.plan(construction: c, target: FontDesignUnits(4000), limits: .init(parts: 3))
    }
    #expect(throws: OpenTypeStretchFailure.budget("repetitions")) {
        _ = try OpenTypeStretchPlanner.plan(construction: c, target: FontDesignUnits(4000), limits: .init(repeats: 1))
    }
    #expect(throws: OpenTypeStretchFailure.budget("work")) {
        _ = try OpenTypeStretchPlanner.plan(construction: c, target: FontDesignUnits(4000), limits: .init(work: 1))
    }
    #expect(throws: OpenTypeStretchFailure.budget("configuration")) { _ = try OpenTypeStretchLimits(parts: 1025) }
    #expect(throws: OpenTypeStretchFailure.budget("configuration")) { _ = try OpenTypeStretchLimits(repeats: 513) }
    #expect(throws: OpenTypeStretchFailure.budget("configuration")) { _ = try OpenTypeStretchLimits(work: 100001) }
    // Only emitted instances consume remaining request capacity: brace r0 has
    // three output parts although its trusted source has five distinct slots.
    let candidateBrace = try data.construction(of: data.glyph(for: 123), direction: .vertical)
    let brace = try #require(candidateBrace)
    let zeroRepeat = try OpenTypeStretchPlanner.plan(construction:brace,target:FontDesignUnits(4000),limits:.init(parts:3))
    #expect(zeroRepeat.glyphs.count == 3 && zeroRepeat.repeatCountPerExtender == 0)
}
