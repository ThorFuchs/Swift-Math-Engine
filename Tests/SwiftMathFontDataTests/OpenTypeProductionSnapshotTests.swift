import Foundation
import Testing
import SwiftMathModel
import SwiftMathOpenTypeResources
@testable import SwiftMathFontData

private func stixRawSnapshot() throws -> OpenTypeFontData {
    let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
    return try .init(bytes:Array(OpenTypeMathResources.stixData()),resource:identity.font,mathSHA256:identity.mathSHA256)
}

@Test func openTypeActualSTIXSnapshotMatchesIndependentCmapAdvanceAndRawScales() throws {
    let data = try stixRawSnapshot()
    #expect(data.rawMath.constants.scalar["ScriptPercentScaleDown"] == 70)
    #expect(data.rawMath.constants.scalar["ScriptScriptPercentScaleDown"] == 55)
    // Exact independent P15/W17 fontTools observations, not C-generated expected values.
    for (scalar,glyph,advance) in [(UInt32(0x1d434),UInt16(3300),681.0),(0x1d449,3321,640),(0x210e,1224,569),(0x2212,1197,720),(0x1d6fc,4015,585)] {
        let id = try data.glyph(for:scalar)
        #expect(id.rawValue == glyph)
        #expect(try data.advance(of:id).value == advance)
    }
    #expect(OpenTypeEverydayContract.logicalScalars.allSatisfy { (try? data.glyph(for:$0)) != nil })
    #expect(throws:(any Error).self) { _ = try data.glyph(for:0x1d455) }
    #expect(data.decoderRevision == OpenTypeMathContract.decoderRevision)
    #expect(data.rawDecoderRevision == OpenTypeMathDecoder.revision)
    #expect(data.decoderRevision != data.rawDecoderRevision)
    #expect(data.devicePolicy == OpenTypeMathContract.devicePolicy)
}
@Test func openTypeActualSTIXKernBoundariesAbsentAndPresentZeroStayDistinct() throws {
    let data = try stixRawSnapshot(), v = GlyphID(rawValue:3321), a = GlyphID(rawValue:3300)
    for (height,expected) in [(155.99,-222.0),(156.0,-118.0),(279.99,-118.0),(280.0,202.0)] {
        #expect(try data.kern(of:v,corner:.bottomRight,at:FontDesignUnits(height))?.value == expected)
    }
    #expect(try data.kern(of:a,corner:.topLeft,at:.zero) == nil)
    #expect(try data.italicCorrection(of:a) == nil)
    #expect(try data.italicCorrection(of:v)?.value == 100)
    // Explicit raw zero italic correction, distinct from an absent one.
    #expect(try data.italicCorrection(of:GlyphID(rawValue:3431))?.value == 0)
}
@Test func openTypeSnapshotCannotBeCreatedWithCorruptedBytesOrForeignMathDigest() throws {
    let identity = try OpenTypeMathResourceIdentity.packaged(.stixTwo), original = try OpenTypeMathResources.stixData()
    var changed = Array(original); changed[changed.count-1] ^= 1
    #expect(throws:OpenTypeDecodeFailure.invalid("font SHA256")) {
        _ = try OpenTypeFontData(bytes:changed,resource:identity.font,mathSHA256:identity.mathSHA256)
    }
    #expect(throws:OpenTypeDecodeFailure.invalid("MATH SHA256")) {
        _ = try OpenTypeFontData(bytes:Array(original),resource:identity.font,mathSHA256:SHA256Digest(String(repeating:"0",count:64)))
    }
}
