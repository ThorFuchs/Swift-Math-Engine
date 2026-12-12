import Testing
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources
@testable import SwiftMathLayout

/// Vector controls using real construction plans and explicitly synthetic ink.
/// They are not source-to-layout, native font observations or optical evidence.
struct OpenTypeW25FixedDelimiterPlacementTests {
    private func fixture(_ scalar: UInt32, target: Double) throws -> (OpenTypeFontData,OpenTypeStretchPlan) {
        let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.mathData(.stixTwo)),
            resource:identity.font,mathSHA256:identity.mathSHA256)
        let glyph = try data.glyph(for:scalar)
        let candidate = try data.construction(of:glyph,direction:.vertical)
        let c = try #require(candidate)
        return (data,try OpenTypeStretchPlanner.plan(construction:c,target:.init(target)))
    }

    private func observations(_ p: OpenTypeStretchPlan) throws -> [OpenTypeGlyphMeasurement] {
        try p.glyphs.enumerated().map { index,part in
            try .init(glyph:part.glyph,advance:.init(600+Double(index)*100),
                inkX:.init(-20),inkY:.init(-300-Double(index)*10),inkWidth:.init(550),inkHeight:.init(900))
        }
    }

    @Test func readyVariantKeepsNativeBaselineAndActualInkDespiteAxis() throws {
        let (_,p) = try fixture(40,target:1800)
        #expect(p.kind == .variant)
        let glyphs = try observations(p)
        for axis in [-100.0,258,900] {
            let g = try OpenTypeFixedDelimiterPlacement.geometry(p,axis:.init(axis),observations:glyphs)
            #expect(g.placements.count == 1)
            #expect(g.placements[0].baseline.value == 0 && g.placements[0].x.value == 0)
            #expect(g.advance.value == 600)
            #expect(g.logicalBottom.value == -300 && g.logicalTop.value == 600)
        }
    }

    @Test func assemblyUsesNominalAxisAndOriginalOffsetsWithUnequalAdvances() throws {
        // Bar target1800 is an actual ordinal2 target requiring real assembly.
        let (data,p) = try fixture(124,target:1800)
        #expect(p.kind == .assembly)
        let glyphs = try observations(p), axis = try data.length(.axisHeight)
        let g = try OpenTypeFixedDelimiterPlacement.geometry(p,axis:axis,observations:glyphs)
        #expect(g.placements.count == p.glyphs.count)
        #expect((g.logicalBottom.value+g.logicalTop.value)/2 == axis.value)
        #expect(g.logicalTop.value-g.logicalBottom.value == p.extent.value)
        let width = try #require(glyphs.map(\.advance.value).max())
        #expect(g.advance.value == width)
        for i in p.glyphs.indices {
            #expect(g.placements[i].measurement.glyph == p.glyphs[i].glyph)
            #expect(g.placements[i].x.value == (width-glyphs[i].advance.value)/2)
            #expect(g.placements[i].baseline.value+glyphs[i].inkY.value == g.logicalBottom.value+p.glyphs[i].offset.value)
        }
    }

    @Test func missingReorderedAndForeignObservationsRefuseBeforePlacement() throws {
        let (_,p) = try fixture(40,target:4000)
        let glyphs = try observations(p)
        #expect(p.kind == .assembly && glyphs.count > 1)
        #expect(throws:(any Error).self) {
            try OpenTypeFixedDelimiterPlacement.geometry(p,axis:.init(258),observations:Array(glyphs.dropLast()))
        }
        #expect(throws:(any Error).self) {
            try OpenTypeFixedDelimiterPlacement.geometry(p,axis:.init(258),observations:Array(glyphs.reversed()))
        }
        let foreign = try OpenTypeGlyphMeasurement(glyph:.init(rawValue:1),advance:.init(600),
            inkX:.zero,inkY:.zero,inkWidth:.init(500),inkHeight:.init(900))
        #expect(throws:(any Error).self) {
            try OpenTypeFixedDelimiterPlacement.geometry(p,axis:.init(258),observations:Array(repeating:foreign,count:glyphs.count))
        }
        #expect(try OpenTypeFixedDelimiterPlacement.geometry(p,axis:.init(258),observations:glyphs).placements.count == glyphs.count)
    }

    @Test func overflowingNativeBoundsRefuseWithoutRecentering() throws {
        let (_,p) = try fixture(40,target:1800)
        let glyph = try #require(p.glyphs.first)
        let huge = try OpenTypeGlyphMeasurement(glyph:glyph.glyph,advance:.init(1),inkX:.zero,
            inkY:.init(Double.greatestFiniteMagnitude),inkWidth:.init(1),inkHeight:.init(Double.greatestFiniteMagnitude))
        #expect(throws:(any Error).self) {
            try OpenTypeFixedDelimiterPlacement.geometry(p,axis:.zero,observations:[huge])
        }
    }
}
