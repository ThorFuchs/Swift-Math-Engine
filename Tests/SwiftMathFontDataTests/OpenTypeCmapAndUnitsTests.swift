import Testing
import SwiftMathModel
@testable import SwiftMathFontData

private func otWords(_ values: [Int]) -> [UInt8] {
    values.flatMap { [UInt8(($0 & 0xffff) >> 8), UInt8($0 & 255)] }
}
private func otLongs(_ values: [Int]) -> [UInt8] {
    values.flatMap { [UInt8(($0 >> 24) & 255), UInt8(($0 >> 16) & 255), UInt8(($0 >> 8) & 255), UInt8($0 & 255)] }
}
private func otCmap12(_ groups: [Int]) -> [UInt8] {
    // One Windows full-Unicode subtable at12; length16+12*groupCount.
    otWords([0,1,3,10]) + otLongs([12]) + otWords([12,0]) +
        otLongs([16 + groups.count * 4,0,groups.count / 3]) + otLongs(groups)
}
private func otCmap4(rangeOffset: Int = 0, delta: Int = -58, extraGlyph: Int? = nil) -> [UInt8] {
    // Two segments: A and required FFFF end marker. A maps to7 by signed delta,
    // or to5+2 using a glyph-array word at32 (rangeOffset4 from position28).
    let table = [4,extraGlyph == nil ? 32 : 34,0,4,4,1,0,65,65535,0,65,65535,delta,1,rangeOffset,0]
    return otWords([0,1,3,1]) + otLongs([12]) + otWords(table + (extraGlyph.map { [$0] } ?? []))
}

@Test func openTypeCmap12UsesActualSupplementaryScalarsAndRejectsMissingGlyphs() throws {
    let map = try OpenTypeCmap(bytes:otCmap12([65,67,4,0x210e,0x210e,20,0x1d434,0x1d435,10]),glyphCount:64,limits:.init())
    #expect(try map.glyph(for:65).rawValue == 4)
    #expect(try map.glyph(for:67).rawValue == 6)
    #expect(try map.glyph(for:0x210e).rawValue == 20)
    #expect(try map.glyph(for:0x1d435).rawValue == 11)
    #expect(throws:OpenTypeDecodeFailure.missing("Unicode scalar in selected font")) { _ = try map.glyph(for:68) }
    #expect(throws:OpenTypeDecodeFailure.unsupported("non-Unicode scalar")) { _ = try map.glyph(for:0xd800) }
}
@Test func openTypeCmap12RangesBudgetAndEveryTruncatedPrefixFailClosed() throws {
    let bytes = otCmap12([65,67,4])
    for count in 0..<bytes.count {
        #expect(throws:(any Error).self) { _ = try OpenTypeCmap(bytes:Array(bytes.prefix(count)),glyphCount:64,limits:.init()) }
    }
    for bad in [[67,65,4], [65,67,63], [0xd800,0xd800,3], [65,65,2,65,65,3]] {
        #expect(throws:(any Error).self) { _ = try OpenTypeCmap(bytes:otCmap12(bad),glyphCount:64,limits:.init()) }
    }
    #expect(throws:OpenTypeDecodeFailure.budget("decoded entries")) {
        _ = try OpenTypeCmap(bytes:bytes,glyphCount:64,limits:.init(entries:1))
    }
}
@Test func openTypeCmap4SignedDeltaAndRelativeGlyphArrayHaveNoReplacementFallback() throws {
    let delta = try OpenTypeCmap(bytes:otCmap4(),glyphCount:64,limits:.init())
    let array = try OpenTypeCmap(bytes:otCmap4(rangeOffset:4,delta:2,extraGlyph:5),glyphCount:64,limits:.init())
    #expect(try delta.glyph(for:65).rawValue == 7)
    #expect(try array.glyph(for:65).rawValue == 7)
    #expect(throws:(any Error).self) { _ = try delta.glyph(for:0xffff) }
    #expect(throws:(any Error).self) { _ = try delta.glyph(for:0x1d434) }
    let missing = try OpenTypeCmap(bytes:otCmap4(rangeOffset:4,delta:2,extraGlyph:0),glyphCount:64,limits:.init())
    #expect(throws:(any Error).self) { _ = try missing.glyph(for:65) }
}
@Test func openTypeCmap4HeaderAliasAndEscapedRangesAreRejectedBeforeLookup() {
    for offset in [2,3,8,65534] {
        #expect(throws:(any Error).self) {
            _ = try OpenTypeCmap(bytes:otCmap4(rangeOffset:offset,delta:2,extraGlyph:5),glyphCount:64,limits:.init())
        }
    }
}
@Test func openTypeKernHeightEqualitySelectsNextIntervalAndRetainsPresentZero() throws {
    func raw(_ value: Int) -> OpenTypeRawMathValue {
        .init(value:value,parentOffset:0,recordOffset:0,deviceRelativeOffset:0,device:nil)
    }
    let table = OpenTypeRawMathKern(offset:0,correctionHeights:[raw(-100),raw(200)],kernValues:[raw(-40),raw(0),raw(30)])
    for (height,kern) in [(-101.0,-40.0),(-100,0),(199.999,0),(200,30),(1000,30)] {
        #expect(try OpenTypeFontData.kern(table,at:FontDesignUnits(height)).value == kern)
    }
}
@Test func openTypeDesignUnitsScaleOnceAndRejectOverflowUnderflowOrInvalidSize() throws {
    #expect(try OpenTypeFontData.scale(FontDesignUnits(250),at:DrawingPoints(20),unitsPerEm:1000).value == 5)
    #expect(try OpenTypeFontData.scale(FontDesignUnits(-100),at:DrawingPoints(40),unitsPerEm:1000).value == -4)
    #expect(try OpenTypeFontData.scale(.zero,at:DrawingPoints(20),unitsPerEm:1000) == .zero)
    #expect(throws:(any Error).self) {
        _ = try OpenTypeFontData.scale(FontDesignUnits(1),at:DrawingPoints(Double.leastNonzeroMagnitude),unitsPerEm:1000)
    }
    #expect(throws:(any Error).self) {
        _ = try OpenTypeFontData.scale(FontDesignUnits(Double.greatestFiniteMagnitude),at:DrawingPoints(4096),unitsPerEm:1000)
    }
    #expect(throws:(any Error).self) { _ = try OpenTypeFontData.scale(FontDesignUnits(1),at:.zero,unitsPerEm:1000) }
}
