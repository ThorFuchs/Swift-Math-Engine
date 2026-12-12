import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources
import SwiftMathFontData

/// Actual pinned-byte raw snapshot; no Apple/native font owner or preparation.
@Test func openTypeStructuralLengthsKeepSignedDegreeKernAndUnsignedOperatorHeightUnits() throws {
    let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
    let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.stixData()),resource:identity.font,mathSHA256:identity.mathSHA256)
    let after = try data.length(.radicalKernAfterDegree)
    #expect(after.value < 0)
    #expect(try data.points(after,at:DrawingPoints(20)).value < 0)
    let height = try data.scalarLength(.displayOperatorMinHeight)
    // This is a font length, potentially greater than one em or100. It must not
    // pass through the 0...100 percentage type or be interpreted as em itself.
    #expect(height.value > 100)
    let points = try data.points(height,at:DrawingPoints(20)).value
    #expect(abs(points-height.value*20/Double(identity.font.unitsPerEm)) <= 1e-12)
    let twice = try data.points(height,at:DrawingPoints(40)).value
    #expect(abs(twice-2*points) <= 1e-12)
    #expect(data.devicePolicy == identity.devicePolicy)
}

@Test func openTypeStructuralDegreePercentageRemainsDimensionlessAcrossPointSizes() throws {
    let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
    let data = try OpenTypeFontData(bytes:Array(OpenTypeMathResources.stixData()),resource:identity.font,mathSHA256:identity.mathSHA256)
    let degree = try data.radicalDegreeBottomRaisePercentage()
    #expect(degree.value <= 100)
    #expect(Int(degree.value) == data.rawMath.constants.scalar["RadicalDegreeBottomRaisePercent"])
    #expect(try data.percentage(.script).value == 70)
    #expect(try data.percentage(.scriptScript).value == 55)
    // Callers multiply a selected physical sign height by degree/100; the script
    // size API deliberately retains its different, positive-size-only contract.
    #expect(try MathPercentage(0).value == 0)
    #expect(throws:(any Error).self) { _ = try MathPercentage(0).applying(toNominal:DrawingPoints(20)) }
}
