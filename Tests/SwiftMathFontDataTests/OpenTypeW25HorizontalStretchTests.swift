import Testing
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources

struct OpenTypeW25HorizontalStretchTests {
    private func data() throws -> OpenTypeFontData {
        let id = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        return try .init(bytes:Array(OpenTypeMathResources.mathData(.stixTwo)),resource:id.font,mathSHA256:id.mathSHA256)
    }

    @Test func actualFiniteAccentVariantsUseStrictBoundariesAndSeparateHorizontalPolicy() throws {
        let d = try data()
        for scalar in [UInt32(0x302),0x303,0x30C,0x20D7] {
            let candidate = try d.construction(of:d.glyph(for:scalar),direction:.horizontal)
            let c = try #require(candidate)
            #expect(c.variants.count == 6) // separate raw FontTools observation
            for (index,v) in c.variants.enumerated() {
                let p = try OpenTypeStretchPlanner.planHorizontal(construction:c,target:v.advance)
                #expect(p.policy == OpenTypeStretchPlanner.horizontalPolicy)
                #expect(p.kind == .variant && p.variantIndex == index && p.extent == v.advance)
                #expect(p.glyphs.first?.glyph == v.glyph && p.constructionKey == c.key)
            }
            #expect(throws:OpenTypeStretchFailure.unsupportedDirection) {
                try OpenTypeStretchPlanner.plan(construction:c,target:.init(1000))
            }
        }
    }

    @Test func absentWideAssemblyRemainsUnsupportedAndRealVectorAssemblyRetainsItsParts() throws {
        let d = try data()
        let candidate = try d.construction(of:d.glyph(for:0x302),direction:.horizontal)
        let hat = try #require(candidate)
        #expect(hat.assembly == nil)
        let maximum = try #require(hat.variants.last?.advance)
        #expect(throws:OpenTypeStretchFailure.insufficientConstruction) {
            try OpenTypeStretchPlanner.planHorizontal(construction:hat,target:.init(maximum.value.nextUp))
        }
        let candidateVector = try d.construction(of:d.glyph(for:0x20D7),direction:.horizontal)
        let vector = try #require(candidateVector)
        let p = try OpenTypeStretchPlanner.planHorizontal(construction:vector,target:.init(7000))
        #expect(p.kind == .assembly && p.extent.value >= 7000)
        let actual = Set((vector.assembly?.parts ?? []).map(\.glyph))
        #expect(p.glyphs.allSatisfy { actual.contains($0.glyph) && $0.offset.value >= 0 })
        #expect(p.overlaps.allSatisfy { $0.value >= vector.minimumConnectorOverlap.value })
        #expect(p.glyphs.count <= OpenTypeStretchLimits.maximumParts)
    }

    @Test func horizontalLimitsAndVerticalDirectionRemainClosed() throws {
        let d = try data()
        let candidate = try d.construction(of:d.glyph(for:0x20D7),direction:.horizontal)
        let vector = try #require(candidate)
        #expect(throws:(any Error).self) {
            try OpenTypeStretchPlanner.planHorizontal(construction:vector,target:.init(7000),limits:.init(parts:1,work:1))
        }
        let candidateVertical = try d.construction(of:d.glyph(for:40),direction:.vertical)
        let vertical = try #require(candidateVertical)
        #expect(throws:OpenTypeStretchFailure.unsupportedDirection) {
            try OpenTypeStretchPlanner.planHorizontal(construction:vertical,target:.init(1000))
        }
        #expect(try OpenTypeStretchPlanner.plan(construction:vertical,target:.init(1000)).policy == OpenTypeStretchPlanner.policy)
    }
}
