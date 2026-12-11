import Foundation
import XCTest
import CoreText
import Darwin
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources
@testable import SwiftMathAppleFonts

private final class OpenTypeThreadProbe {
    let face: OpenTypeNativeFace
    var rejected = false
    init(_ face: OpenTypeNativeFace) { self.face = face }
}

/// Actual original font/native envelope only. These are O0 machinery controls,
/// not source/projection/layout/D drawing or an inherited P15 probe result.
final class OpenTypeNativeFaceTests: XCTestCase {
    private func face() throws -> OpenTypeNativeFace {
        let id = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        return try .init(bytes:OpenTypeMathResources.stixData(),resource:id.font,mathSHA256:id.mathSHA256)
    }
    func testExactActualEnvelopeAndAdvanceThenRejectsAccessAfterClose() throws {
        let native = try face(); defer { try? native.close() }
        let glyph = try native.measure(GlyphID(rawValue:3321))
        XCTAssertEqual(glyph.advance.value,640)
        var calls = 0
        let receipt = try native.withFont(pointSize:DrawingPoints(40),providerRevision:OpenTypeFontProvider.revision) { font in
            calls += 1
            XCTAssertEqual(CTFontGetSize(font),40)
            XCTAssertEqual(CTFontGetUnitsPerEm(font),1000)
            XCTAssertEqual(CTFontGetGlyphCount(font),6760)
            XCTAssertEqual(CTFontCopyPostScriptName(font) as String,"STIXTwoMath-Regular")
            XCTAssertEqual(CTFontGetMatrix(font),.identity)
            XCTAssertEqual(CTFontCopyVariation(font).map { CFDictionaryGetCount($0) } ?? 0,0)
            XCTAssertNil(CTFontDescriptorCopyAttribute(CTFontCopyFontDescriptor(font),kCTFontFeatureSettingsAttribute))
        }
        XCTAssertEqual(calls,1); XCTAssertEqual(receipt.resource,try OpenTypeMathContract.stixFont())
        XCTAssertEqual(receipt.pointSize.value,40)
        try native.close()
        XCTAssertThrowsError(try native.withFont(pointSize:DrawingPoints(40),providerRevision:OpenTypeFontProvider.revision) { _ in calls += 1 })
        XCTAssertEqual(calls,1)
    }
    func testThrowingCallbackInvalidatesTheFaceAndNeverCallsItAgain() throws {
        enum Stop: Error { case expected }
        let native = try face(); defer { try? native.close() }
        var calls = 0
        XCTAssertThrowsError(try native.withFont(pointSize:DrawingPoints(20),providerRevision:OpenTypeFontProvider.revision) { _ in
            calls += 1; throw Stop.expected
        })
        XCTAssertEqual(calls,1)
        XCTAssertThrowsError(try native.withFont(pointSize:DrawingPoints(20),providerRevision:OpenTypeFontProvider.revision) { _ in calls += 1 })
        XCTAssertEqual(calls,1)
    }
    func testWrongPhysicalThreadIsRejectedBeforeNativeAccessWithoutSendableEscape() throws {
        let native = try face(); defer { try? native.close() }
        let probe = OpenTypeThreadProbe(native)
        var thread: pthread_t?
        // A noncapturing C pthread entry deliberately exercises the negative
        // boundary. Pointer is borrowed until join; no Sendable/serialization claim.
        let status = pthread_create(&thread,nil,{ raw in
            let p = Unmanaged<OpenTypeThreadProbe>.fromOpaque(raw).takeUnretainedValue()
            do { _ = try p.face.withFont(pointSize:DrawingPoints(20),providerRevision:OpenTypeFontProvider.revision) { _ in } }
            catch { p.rejected = true }
            return nil
        },Unmanaged.passUnretained(probe).toOpaque())
        XCTAssertEqual(status,0)
        if status == 0, let thread { XCTAssertEqual(pthread_join(thread,nil),0) }
        XCTAssertTrue(probe.rejected)
        // Wrong-thread failure did not mutate the actual owner on its creating thread.
        _ = try native.measure(GlyphID(rawValue:3321))
    }
}
