import Testing
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources

/// Byte-derived typed access only, without native preparation/profile activation.
struct OpenTypeW25MathAccessTests {
    private func data() throws -> OpenTypeFontData {
        let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        return try .init(bytes:Array(OpenTypeMathResources.mathData(.stixTwo)),
            resource:identity.font,mathSHA256:identity.mathSHA256)
    }

    @Test func structuralConstantsRetainDecodedSignedDesignUnits() throws {
        let d = try data()
        let fields: [OpenTypeFontData.LengthField] = [
            .stackTopShiftUp,.stackTopDisplayStyleShiftUp,.stackBottomShiftDown,.stackBottomDisplayStyleShiftDown,
            .stackGapMin,.stackDisplayStyleGapMin,.accentBaseHeight,.flattenedAccentBaseHeight,
            .overbarVerticalGap,.overbarRuleThickness,.overbarExtraAscender,
            .underbarVerticalGap,.underbarRuleThickness,.underbarExtraDescender]
        for field in fields {
            let raw = try #require(d.rawMath.constants.values[field.rawValue])
            #expect(try d.length(field).value == Double(raw.value))
        }
    }

    @Test func nativeTextXHeightMatchesActualPinnedOS2Reference() throws {
        let d = try data()
        #expect(d.typographicXHeight()?.value == 473)
        let height = try #require(d.typographicXHeight())
        #expect(try d.points(height,at:.init(20)).value == 9.46)
    }

    @Test func attachmentsMatchEveryActualRecordAndPreserveAbsenceAndInvalidGlyphs() throws {
        let d = try data()
        let records = try #require(d.rawMath.glyphInfo?.topAccent?.records)
        #expect(!records.isEmpty)
        let covered = Set(records.map(\.glyph))
        for record in records {
            #expect(try d.topAccentAttachment(of:.init(rawValue:UInt16(record.glyph)))?.value == Double(record.value.value))
        }
        let absent = try #require((1..<Int(d.resource.glyphCount)).first { !covered.contains($0) })
        #expect(try d.topAccentAttachment(of:.init(rawValue:UInt16(absent))) == nil)
        for id in [UInt16(0),UInt16(d.resource.glyphCount)] {
            #expect(throws:(any Error).self) { try d.topAccentAttachment(of:.init(rawValue:id)) }
        }
    }
}
