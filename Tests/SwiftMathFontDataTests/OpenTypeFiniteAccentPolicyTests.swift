import Testing
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources

struct OpenTypeFiniteAccentPolicyTests {
    private func data() throws -> OpenTypeFontData {
        let id = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        return try .init(bytes: Array(OpenTypeMathResources.mathData(.stixTwo)), resource: id.font, mathSHA256: id.mathSHA256)
    }

    @Test func finiteVariantsReportTheirActualUnderfillWithoutChangingStrictPolicy() throws {
        let font = try data()
        for scalar: UInt32 in [0x302, 0x303, 0x30C] {
            let candidate = try font.construction(of: font.glyph(for: scalar), direction: .horizontal)
            let construction = try #require(candidate)
            #expect(construction.assembly == nil)
            let last = try #require(construction.variants.last)
            let target = try FontDesignUnits(last.advance.value.nextUp)
            #expect(throws: OpenTypeStretchFailure.insufficientConstruction) {
                try OpenTypeStretchPlanner.planHorizontal(construction: construction, target: target)
            }
            let plan = try OpenTypeStretchPlanner.planHorizontalFiniteVariant(construction: construction, target: target)
            #expect(plan.policy == OpenTypeStretchPlanner.horizontalFiniteVariantPolicy)
            #expect(plan.kind == .variant && plan.variantIndex == construction.variants.count - 1)
            #expect(plan.target == target && plan.extent == last.advance && plan.extent.value < target.value)
            #expect(plan.glyphs.count == 1 && plan.glyphs[0].glyph == last.glyph)
            let exact = try OpenTypeStretchPlanner.planHorizontalFiniteVariant(construction: construction, target: last.advance)
            #expect(exact.extent == last.advance)
        }
    }

    @Test func malformedAssemblyAndWorkBudgetAreNeverConvertedToFallback() throws {
        let font = try data()
        let arrowCandidate = try font.construction(of: font.glyph(for: 0x2192), direction: .horizontal)
        let arrow = try #require(arrowCandidate)
        // The arrow's repeated extenders have a zero-length connector; they abut.
        let arrowPlan = try OpenTypeStretchPlanner.planHorizontalFiniteVariant(construction: arrow, target: .init(5000))
        #expect(arrowPlan.kind == .assembly && arrowPlan.extent.value >= 5000)
        let hatCandidate = try font.construction(of: font.glyph(for: 0x302), direction: .horizontal)
        let hat = try #require(hatCandidate)
        #expect(throws: OpenTypeStretchFailure.budget("work")) {
            try OpenTypeStretchPlanner.planHorizontalFiniteVariant(construction: hat, target: .init(5000), limits: .init(work: 1))
        }
    }
}
