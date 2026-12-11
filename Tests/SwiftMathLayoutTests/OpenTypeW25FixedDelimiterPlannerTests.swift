import Testing
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources
@testable import SwiftMathLayout

/// Real pinned bytes and the existing bounded planner. These are raw geometry
/// tests, not compiler/native/source-to-layout or font-loading observations.
struct OpenTypeW25FixedDelimiterPlannerTests {
    private func fixture() throws -> (OpenTypeFontData,OpenTypeGlyphConstruction) {
        let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.mathData(.stixTwo)),
            resource:identity.font,mathSHA256:identity.mathSHA256)
        let glyph = try data.glyph(for:0x28) // existing selected logical parenthesis
        let candidate = try data.construction(of:glyph,direction:.vertical)
        let construction = try #require(candidate)
        return (data,construction)
    }

    @Test func fixedOrdinalTargetsUseNominalEmAndActualFontAxis() throws {
        let (data,c) = try fixture()
        for nominal in [20.0,40.0] { for index in 1...4 {
            let p = try OpenTypeFixedDelimiterPlanner.plan(sizeIndex:index,nominalSize:.init(nominal),data:data,construction:c)
            #expect(p.renderSize.value == nominal)
            #expect(p.target.value == Double([1200,1800,2400,3000][index-1]))
            #expect(p.assemblyAxis == (try data.length(.axisHeight)))
            let expectedPoints = Double([24,36,48,60][index-1]) * (nominal / 20)
            #expect(try data.points(p.target,at:p.renderSize).value == expectedPoints)
        } }
    }

    @Test func eachTargetUsesOnlyItsRealConstructionAndRetainsStrictExtent() throws {
        let (data,c) = try fixture()
        let physicalIDs = Set([c.key.baseGlyph] + c.variants.map(\.glyph) + (c.assembly?.parts.map(\.glyph) ?? []))
        for index in 1...4 {
            let p = try OpenTypeFixedDelimiterPlanner.plan(sizeIndex:index,nominalSize:.init(20),data:data,construction:c)
            #expect(p.physical.constructionKey == c.key)
            #expect(p.physical.extent.value >= p.target.value)
            #expect(!p.physical.glyphs.isEmpty)
            #expect(p.physical.glyphs.count <= OpenTypeStretchLimits.maximumParts)
            #expect(p.physical.glyphs.allSatisfy { physicalIDs.contains($0.glyph) })
            #expect(p.physical.workEntries <= OpenTypeStretchLimits.maximumWork)
        }
    }

    @Test func invalidOrdinalOrSizeRefusesBeforePlanningAndNextValidPlanSurvives() throws {
        let (data,c) = try fixture()
        for index in [0,5] {
            #expect(throws:(any Error).self) {
                try OpenTypeFixedDelimiterPlanner.plan(sizeIndex:index,nominalSize:.init(20),data:data,construction:c)
            }
        }
        for size in [0.0,4097.0] {
            #expect(throws:(any Error).self) {
                try OpenTypeFixedDelimiterPlanner.plan(sizeIndex:1,nominalSize:.init(size),data:data,construction:c)
            }
        }
        #expect(try OpenTypeFixedDelimiterPlanner.plan(sizeIndex:1,nominalSize:.init(20),data:data,construction:c).target.value == 1200)
    }

    @Test func loweredWorkBudgetAndUnrepresentableScaleDoNotRelaxTheConstruction() throws {
        let (data,c) = try fixture()
        #expect(throws:(any Error).self) {
            try OpenTypeFixedDelimiterPlanner.plan(sizeIndex:4,nominalSize:.init(20),data:data,construction:c,
                limits:.init(parts:1,work:1))
        }
        #expect(throws:(any Error).self) {
            try OpenTypeFixedDelimiterPlanner.plan(sizeIndex:1,nominalSize:.init(Double.leastNonzeroMagnitude),data:data,construction:c)
        }
        #expect(try OpenTypeFixedDelimiterPlanner.plan(sizeIndex:4,nominalSize:.init(20),data:data,construction:c).physical.extent.value >= 3000)
    }
}
