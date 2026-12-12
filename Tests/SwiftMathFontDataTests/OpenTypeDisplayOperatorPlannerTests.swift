import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources
@testable import SwiftMathFontData

/// Pure byte-derived MATH policy controls, not native preparation/drawing.
struct OpenTypeDisplayOperatorPlannerTests {
    private func data() throws -> OpenTypeFontData {
        let id = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        return try .init(bytes:Array(OpenTypeMathResources.mathData(.stixTwo)),resource:id.font,mathSHA256:id.mathSHA256)
    }

    @Test func actualPinnedOperatorsKeepTheMinimumAndFiniteShortfallExplicit() throws {
        let data = try data(), minimum = try data.scalarLength(.displayOperatorMinHeight)
        #expect(minimum.value == 1800)
        // Independent FontTools raw observations supply these three fixed extents.
        for (scalar,extent,meets) in [(UInt32(0x2211),1326.0,false),(0x220F,1331.0,false),(0x222B,2347.0,true)] {
            let glyph = try data.glyph(for:scalar)
            let construction = try data.construction(of:glyph,direction:.vertical)
            let c = try #require(construction)
            let selected = try OpenTypeDisplayOperatorPlanner.plan(construction:c,minimum:minimum)
            #expect(selected.requestedMinimum == minimum)
            #expect(selected.meetsMinimum == meets)
            #expect(selected.physicalPlan.extent.value == extent)
            #expect(selected.physicalPlan.target == selected.physicalPlan.extent)
            #expect(selected.physicalPlan.glyphs.count == 1)
            #expect(selected.physicalPlan.kind == .variant)
            #expect(selected.physicalPlan.repeatCountPerExtender == 0)
            #expect(selected.reason == (meets ? .firstVariantMeetingMinimum:.largestNonBaseVariantBelowMinimum))
            #expect(selected.physicalPlan.glyphs.first?.glyph != c.key.baseGlyph)
        }
    }

    @Test func largeOperatorSelectionDoesNotRelaxTheOldStrictStretchTarget() throws {
        let data = try data(), glyph = try data.glyph(for:0x2211)
        let construction = try data.construction(of:glyph,direction:.vertical)
        let c = try #require(construction)
        let minimum = try FontDesignUnits(1800)
        do {
            _ = try OpenTypeStretchPlanner.plan(construction:c,target:minimum)
            Issue.record("Old strict sum stretch target was silently lowered")
        } catch let failure as OpenTypeStretchFailure {
            #expect(failure == .insufficientConstruction)
        }
        let sufficient = try OpenTypeDisplayOperatorPlanner.plan(construction:c,minimum:FontDesignUnits(1200))
        #expect(sufficient.meetsMinimum)
        #expect(sufficient.physicalPlan.variantIndex == 1)
        let base = try OpenTypeDisplayOperatorPlanner.plan(construction:c,minimum:.zero)
        #expect(base.meetsMinimum)
        #expect(base.physicalPlan.variantIndex == 0)
    }

    @Test func missingNonBaseAndBoundedWorkRefuseWithoutAssemblyOrSyntheticGrowth() throws {
        let data = try data(), glyph = try data.glyph(for:0x2211)
        let construction = try data.construction(of:glyph,direction:.vertical)
        let c = try #require(construction)
        let onlyBase = OpenTypeGlyphConstruction(key:c.key,minimumConnectorOverlap:c.minimumConnectorOverlap,
            variants:Array(c.variants.prefix(1)),assembly:nil)
        do {
            _ = try OpenTypeDisplayOperatorPlanner.plan(construction:onlyBase,minimum:FontDesignUnits(1800))
            Issue.record("Missing non-base operator variant was synthesized")
        } catch let failure as OpenTypeStretchFailure { #expect(failure == .insufficientConstruction) }
        do {
            _ = try OpenTypeDisplayOperatorPlanner.plan(construction:c,minimum:FontDesignUnits(1800),limits:.init(work:1))
            Issue.record("Finite operator work budget was ignored")
        } catch let failure as OpenTypeStretchFailure {
            if case .budget = failure {} else { Issue.record("Wrong bounded-work failure") }
        }
    }
}
