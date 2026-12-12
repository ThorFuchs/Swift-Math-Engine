// C16 production-owned transfer of reviewed P15 source; no Research target dependency.
// Original: 6f91b574a6e963d6d570ea3d0a3454f7c95066ef:Research/Performance/P15/OpenTypeMath/Prototype/Tests/OpenTypeMathPrototypeTests/MathDecoderTests.swift
// Original SHA256: d7fe53c5fdbb75f52d4ae5abdb1f19592550da1098c5d5c95f88c572d4c05143
import Testing
import SwiftMathModel
@testable import SwiftMathFontData

// Hand-calculated vectors. No generator calls the decoder or its field-name list.
private func put(_ n: Int, _ p: Int, into b: inout [UInt8]) {
    let raw = n & 0xffff; b[p] = UInt8(raw >> 8); b[p + 1] = UInt8(raw & 255)
}
private func words(_ w: [Int]) -> [UInt8] { w.flatMap { [UInt8(($0 & 0xffff) >> 8), UInt8($0 & 255)] } }
private func vector() -> [UInt8] {
    // MATH header -> OpenTypeRawConstants at0x20. OpenTypeRawConstants fixed extent214, Device at0xF6.
    var b = [UInt8](repeating: 0, count: 254)
    put(1, 0, into: &b); put(32, 4, into: &b)
    put(80, 32, into: &b); put(60, 34, into: &b); put(1300, 36, into: &b); put(1400, 38, into: &b)
    put(-123, 44, into: &b); put(214, 46, into: &b); put(60, 244, into: &b)
    put(10, 246, into: &b); put(13, 248, into: &b); put(2, 250, into: &b); put(0x17f8, 252, into: &b)
    return b
}
private func decoder(_ b: [UInt8], glyphs: Int = 16) throws -> OpenTypeMathDecoder { try .init(table: b, glyphCount: glyphs) }

@Test func openTypeTransfer_independentConstantsAndRelativeDeviceVector() throws {
    let table = try decoder(vector()).decode(), axis = try #require(table.constants.values["AxisHeight"])
    #expect(table.constants.scalar.count == 5 && table.constants.values.count == 51)
    #expect(table.constants.scalar["ScriptPercentScaleDown"] == 80)
    #expect(table.constants.scalar["RadicalDegreeBottomRaisePercent"] == 60)
    #expect(axis.value == -123 && axis.parentOffset == 32 && axis.recordOffset == 44)
    #expect(axis.deviceRelativeOffset == 214 && axis.device?.offset == 246)
    #expect(axis.device?.packedWords == [0x17f8] && axis.device?.deltas == [1, 7, -1, -8])
    #expect(table.glyphInfo == nil && table.variants == nil)
    #expect(table.devicePolicy == "decodedRawUnappliedDesignUnits")
}
@Test func openTypeTransfer_everyTruncatedVectorPrefixIsRejected() {
    let full = vector()
    for length in 0..<full.count {
        #expect(throws: (any Error).self) { _ = try decoder(Array(full.prefix(length))).decode() }
    }
}
@Test func openTypeTransfer_nullRequiredAndUnsupportedVersionDiffer() {
    var missing = vector(); put(0, 4, into: &missing)
    #expect(throws: OpenTypeDecodeFailure.invalid("null required offset")) { _ = try decoder(missing).decode() }
    var future = vector(); put(2, 0, into: &future)
    #expect(throws: OpenTypeDecodeFailure.unsupported("MATH version")) { _ = try decoder(future).decode() }
}
@Test func openTypeTransfer_escapedAndHeaderAliasingOffsetsAreRejected() {
    var escaped = vector(); put(65535, 46, into: &escaped)
    #expect(throws: (any Error).self) { _ = try decoder(escaped).decode() }
    var alias = vector(); put(2, 46, into: &alias)
    #expect(throws: OpenTypeDecodeFailure.invalid("child inside parent records")) { _ = try decoder(alias).decode() }
}
@Test func openTypeTransfer_coverageFormatsAndCountGlyphOrderChecks() throws {
    #expect(try decoder(words([1, 2, 3, 8])).coverage(0).glyphs == [3, 8])
    #expect(try decoder(words([2, 2, 3, 4, 0, 8, 9, 2])).coverage(0).glyphs == [3, 4, 8, 9])
    for bad in [[1, 2, 8, 3], [1, 2, 3, 3], [2, 2, 3, 4, 0, 4, 5, 2],
                [2, 1, 3, 4, 1], [2, 1, 5, 4, 0], [1, 1, 16], [1, 65535]] {
        #expect(throws: (any Error).self) { _ = try decoder(words(bad)).coverage(0) }
    }
    #expect(throws: (any Error).self) { _ = try decoder(words([1, 1, 3])).coverage(0, expected: 2) }
    #expect(throws: OpenTypeDecodeFailure.unsupported("OpenTypeRawCoverage format 3")) { _ = try decoder(words([3, 0])).coverage(0) }
}
@Test func openTypeTransfer_glyphValueParentAndCoverageVector() throws {
    // Italics parent0:12-byte records; Coverage2 at12; Device at22.
    let b = words([12, 2, -20, 22, 30, 0, 2, 1, 3, 4, 0, 10, 10, 1, 0xc000])
    let info = try decoder(b).valueInfo(0)
    #expect(info.coverage.glyphs == [3, 4])
    #expect(info.records.map(\.value.value) == [-20, 30])
    #expect(info.records[0].value.device?.deltas == [-1])
    #expect(info.records[0].value.device?.offset == 22)
}
@Test func openTypeTransfer_deviceFormatsSignedPackingAndVariationArePreserved() throws {
    #expect(try decoder(words([9, 12, 1, 0xb100])).device(0).deltas == [-2, -1, 0, 1])
    #expect(try decoder(words([9, 10, 3, 0x807f])).device(0).deltas == [-128, 127])
    let variation = try decoder(words([7, 9, 0x8000])).device(0)
    #expect(variation.first == 7 && variation.last == 9 && variation.deltas.isEmpty)
    for bad in [[13, 10, 1], [10, 14, 2, 0], [10, 10, 1, 0x4001]] {
        #expect(throws: (any Error).self) { _ = try decoder(words(bad)).device(0) }
    }
}
@Test func openTypeTransfer_kernHeightsAndLastIntervalVector() throws {
    let b = words([2, -100, 0, 200, 0, -40, 0, -10, 0, 30, 0])
    let k = try decoder(b).mathKern(0)
    #expect(k.correctionHeights.map(\.value) == [-100, 200])
    #expect(k.kernValues.map(\.value) == [-40, -10, 30])
    var bad = b; put(-101, 6, into: &bad)
    #expect(throws: (any Error).self) { _ = try decoder(bad).mathKern(0) }
}
@Test func openTypeTransfer_independentVariantsAndAssemblyOffsets() throws {
    // OpenTypeRawVariants header14B; Coverages at14/20; constructions26/34; assembly42.
    let b = words([10, 14, 20, 1, 1, 26, 34, 1, 1, 3, 1, 1, 4,
                   16, 1, 5, 600, 0, 1, 6, 700, 5, 0, 2,
                   7, 0, 50, 600, 0, 8, 50, 0, 600, 1])
    let v = try decoder(b).variants(0), a = try #require(v.vertical.first?.assembly)
    #expect(v.minConnectorOverlap == 10 && v.vertical.first?.glyph == 3 && v.horizontal.first?.glyph == 4)
    #expect(v.vertical.first?.variants.first?.glyph == 5 && v.horizontal.first?.variants.first?.advance == 700)
    #expect(a.offset == 42 && a.italics.value == 5 && a.parts.map(\.glyph) == [7, 8])
    #expect(a.parts.map(\.flags) == [0, 1])
    var bad = b; put(2, 66, into: &bad)
    #expect(throws: (any Error).self) { _ = try decoder(bad).variants(0) }
    var huge = b; put(1025, 46, into: &huge)
    #expect(throws: OpenTypeDecodeFailure.budget("assembly parts")) { _ = try decoder(huge).variants(0) }
}
@Test func openTypeTransfer_sharedGlobalBudgetAndOverflowAreRejected() {
    #expect(throws: OpenTypeDecodeFailure.budget("decoded entries")) {
        _ = try OpenTypeMathDecoder(table: vector(), glyphCount: 16, limits: .init(entries: 55)).decode()
    }
    #expect(throws: (any Error).self) { _ = try otAdd(Int.max, 1) }
    #expect(throws: (any Error).self) { _ = try otMultiply(Int.max, 2) }
    #expect(throws: (any Error).self) { _ = try OpenTypeCheckedReader(bytes: [0, 0]).u16(Int.max) }
}
@Test func openTypeTransfer_oversizedConnectorIsRawDataWithExplicitUnqualifiedGeometry() throws {
    // Independent actual-data-shaped vector, not a geometry pass: one part at6.
    let b = words([0, 0, 1, 3, 1000, 1000, 451, 1])
    let a = try decoder(b).assembly(0)
    #expect(a.parts[0].startConnector == 1000 && a.parts[0].fullAdvance == 451)
    #expect(a.connectorExceedsFullAdvanceParts == [0])
    #expect(a.layoutStatus == "notAssessedNotApplied")
    var reserved = b; put(2, 14, into: &reserved)
    #expect(throws: (any Error).self) { _ = try decoder(reserved).assembly(0) }
}
@Test func openTypeTransfer_sharedDeviceAliasesStillConsumeWorkBudget() {
    let b = words([12, 2, -20, 22, 30, 22, 2, 1, 3, 4, 0, 10, 10, 1, 0xc000])
    #expect(throws: OpenTypeDecodeFailure.budget("decoded entries")) {
        _ = try OpenTypeMathDecoder(table: b, glyphCount: 16, limits: .init(entries: 8)).valueInfo(0)
    }
}
@Test func openTypeTransfer_staticSFNTEnvelopeMissingTableAndOverlap() throws {
    var b = [UInt8](repeating: 0, count: 106)
    func u32(_ value: Int, _ p: Int, _ bytes: inout [UInt8]) {
        put((value >> 16) & 0xffff, p, into: &bytes); put(value & 0xffff, p + 2, into: &bytes)
    }
    u32(0x4f54544f, 0, &b); put(2, 4, into: &b)
    u32(0x68656164, 12, &b); u32(44, 20, &b); u32(54, 24, &b)
    u32(0x6d617870, 28, &b); u32(100, 36, &b); u32(6, 40, &b)
    u32(0x10000, 44, &b); u32(0x5f0f3cf5, 56, &b); put(1000, 62, into: &b)
    u32(0x5000, 100, &b); put(16, 104, into: &b)
    let font = try OpenTypeSFNT(bytes: b)
    #expect(font.unitsPerEm == 1000 && font.glyphCount == 16)
    #expect(throws: OpenTypeDecodeFailure.missing("MATH")) { _ = try font.table("MATH") }
    var overlap = b; u32(96, 36, &overlap)
    #expect(throws: OpenTypeDecodeFailure.invalid("overlapping OpenTypeSFNT tables")) { _ = try OpenTypeSFNT(bytes: overlap) }
    var duplicate = b; u32(0x68656164, 28, &duplicate)
    #expect(throws: OpenTypeDecodeFailure.invalid("duplicate/unsorted OpenTypeSFNT tags")) { _ = try OpenTypeSFNT(bytes: duplicate) }
    var huge = b; put(257, 4, into: &huge)
    #expect(throws: OpenTypeDecodeFailure.invalid("OpenTypeSFNT table count")) { _ = try OpenTypeSFNT(bytes: huge) }
}
