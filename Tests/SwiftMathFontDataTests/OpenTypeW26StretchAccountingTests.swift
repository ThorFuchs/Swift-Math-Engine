import Foundation
import Testing
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources

struct OpenTypeW26StretchAccountingTests {
    private func construction(_ scalar: UInt32) throws -> OpenTypeGlyphConstruction {
        let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.mathData(.stixTwo)),
            resource:identity.font,mathSHA256:identity.mathSHA256)
        let glyph = try data.glyph(for:scalar)
        let candidate = try data.construction(of:glyph,direction:.vertical)
        return try #require(candidate)
    }

    @Test func observedVariantAndAssemblyKeepWholeOrdinaryPlanBytes() throws {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        for (scalar,target) in [(UInt32(40),1200.0),(UInt32(124),1800.0)] {
            let c = try construction(scalar), target = try FontDesignUnits(target)
            let ordinary = try OpenTypeStretchPlanner.plan(construction:c,target:target)
            var accounting: OpenTypeStretchAccounting? = nil
            let observed = try OpenTypeStretchPlanner.planObserved(construction:c,target:target,accounting:&accounting)
            let actualBytes = try encoder.encode(observed), ordinaryBytes = try encoder.encode(ordinary)
            #expect(actualBytes == ordinaryBytes)
            let record = try #require(accounting)
            #expect(record.succeeded && record.failureDescription == nil)
            #expect(record.constructionKey == c.key && record.target == target)
            #expect(record.generatedPartInstances == observed.glyphs.count)
            #expect(record.workEntries == observed.workEntries)
            #expect(record.remainingWork == record.workLimit-record.workEntries)
            #expect(record.remainingParts == record.partLimit-observed.glyphs.count)
        }
    }

    @Test func outputPartRefusalKeepsCandidateAndConsumedCountsWithoutAllocatingOutput() throws {
        let c = try construction(40), target = try FontDesignUnits(4000)
        let limits = try OpenTypeStretchLimits(parts:1)
        var accounting: OpenTypeStretchAccounting? = nil
        do {
            _ = try OpenTypeStretchPlanner.planObserved(construction:c,target:target,limits:limits,accounting:&accounting)
            Issue.record("Expected the same bounded output-parts refusal")
        } catch { #expect((error as? OpenTypeStretchFailure) == OpenTypeStretchFailure.budget("output parts")) }
        let record = try #require(accounting)
        #expect(!record.succeeded && record.failureDescription != nil)
        let candidate = try #require(record.candidatePartCount)
        #expect(candidate > record.partLimit)
        #expect(record.generatedPartInstances == 0 && record.remainingParts == 1)
        #expect(record.workEntries > 0 && record.remainingWork == record.workLimit-record.workEntries)
        #expect(record.scannedPartIndex != nil && record.copiesAtPart != nil)
        let recovered = try OpenTypeStretchPlanner.plan(construction:c,target:target)
        #expect(recovered.kind == .assembly)
    }

    @Test func workRefusalDoesNotChargeTheRejectedIncrement() throws {
        let c = try construction(40), target = try FontDesignUnits(4000)
        let limits = try OpenTypeStretchLimits(work:1)
        var accounting: OpenTypeStretchAccounting? = nil
        do {
            _ = try OpenTypeStretchPlanner.planObserved(construction:c,target:target,limits:limits,accounting:&accounting)
            Issue.record("Expected the original work refusal")
        } catch { #expect((error as? OpenTypeStretchFailure) == OpenTypeStretchFailure.budget("work")) }
        let record = try #require(accounting)
        #expect(record.workEntries == 1 && record.remainingWork == 0)
        #expect(record.attemptedWorkIncrement == 1 && record.generatedPartInstances == 0)
    }

    @Test func directionRefusalPreservesOriginalErrorBeforeAnyWork() throws {
        let c = try construction(40), target = try FontDesignUnits(1200)
        var accounting: OpenTypeStretchAccounting? = nil
        do {
            _ = try OpenTypeStretchPlanner.planHorizontalObserved(construction:c,target:target,accounting:&accounting)
            Issue.record("Expected vertical construction to refuse horizontal planning")
        } catch { #expect((error as? OpenTypeStretchFailure) == OpenTypeStretchFailure.unsupportedDirection) }
        let record = try #require(accounting)
        #expect(record.workEntries == 0 && record.generatedPartInstances == 0)
        #expect(record.requestedDirection == .horizontal && record.constructionKey.direction == .vertical)
    }
}
