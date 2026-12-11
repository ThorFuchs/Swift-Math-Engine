import Foundation
import CoreText
import Darwin
import XCTest
import SwiftMathModel
import SwiftMathFontData
import SwiftMathCatalog
import SwiftMathAppleFonts

final class KaTeXFontProviderTests: XCTestCase {
    /// The single W24 everyday owner, built as the headless engine builds it.
    private func w24Provider() throws -> KaTeXFontProvider {
        let shared = try RegistrySnapshot.w24EverydayOwnerSelectionsShared()
        return try KaTeXFontProvider(context: .w24EverydaySource, operatorSelection: shared.operatorDelimiter,
            tableSelection: shared.table, authoringSelection: shared.authoring, featureSelection: shared.feature)
    }

    func testExactProductionClosureAndActualFontUse() throws {
        let provider = try w24Provider()
        defer { try? provider.close() }
        XCTAssertEqual(provider.closure.fonts.count, 20)
        XCTAssertEqual(provider.closure.stage, .observed)
        guard case .katexCompatibility(let commit, let hash) = provider.closure.resolution else { return XCTFail("Production provenance required") }
        XCTAssertEqual(commit, EngineContract.katexCommit)
        XCTAssertEqual(hash.hex, "58781d8b4422cc7a63f0abab0f833c67f586aadbd8d9b9d8a15ea98150c416bc")
        for resource in provider.closure.fonts {
            var calls = 0
            let receipt = try provider.withVerifiedFont(resource.id, pointSize: DrawingPoints(20)) { ct in
                calls += 1
                XCTAssertEqual(CTFontCopyPostScriptName(ct) as String, resource.postScriptName)
                XCTAssertEqual(CTFontGetUnitsPerEm(ct), 1000)
                XCTAssertEqual(CTFontGetGlyphCount(ct), Int(resource.glyphCount))
            }
            XCTAssertEqual(calls, 1)
            XCTAssertEqual(receipt.resource, resource)
            XCTAssertEqual(receipt.pointSize.value, 20)
        }
        let digit = try XCTUnwrap(provider.metrics.glyph(49, face: .main))
        XCTAssertEqual(digit.glyph.rawValue, 20)
        XCTAssertGreaterThan(digit.inkHeight, 0.6)
        XCTAssertNotEqual(digit.inkWidth, KaTeXMetrics.character(49, face: .main)?.advance)
    }

    func testPreparationLocksClosureAndProfile() throws {
        let provider = try w24Provider()
        defer { try? provider.close() }
        let request = ResourcePreparationRequest(profile: provider.context.layoutProfile, resources: provider.closure)
        guard case .prepared(let receipt) = try provider.prepare(request) else { return XCTFail("Missing real preparation") }
        XCTAssertEqual(receipt.request, request)
        guard case .unsupported = try provider.prepare(.init(profile: .openTypeSharedText, resources: provider.closure)) else { return XCTFail("OpenType must stay gated") }
        XCTAssertThrowsError(try PreparedKaTeXMetrics(closure: provider.closure, glyphs: [:], context: .w24EverydaySource))
    }

    func testLifecycleRejectsReentryUnknownFontAndUseAfterClose() throws {
        let provider = try w24Provider(), size = try DrawingPoints(20)
        _ = try provider.withVerifiedFont(KaTeXFace.main.fontID, pointSize: size) { _ in
            XCTAssertThrowsError(try provider.withVerifiedFont(KaTeXFace.main.fontID, pointSize: size) { _ in })
            XCTAssertThrowsError(try provider.close())
            XCTAssertThrowsError(try provider.prepare(.init(profile: provider.context.layoutProfile, resources: provider.closure)))
        }
        XCTAssertThrowsError(try provider.withVerifiedFont(.init(rawValue: "unknown"), pointSize: size) { _ in XCTFail("Unknown font callback") })
        XCTAssertThrowsError(try provider.withVerifiedFont(KaTeXFace.main.fontID, pointSize: .zero) { _ in XCTFail("Invalid size callback") })
        XCTAssertThrowsError(try provider.withVerifiedFont(KaTeXFace.main.fontID, pointSize: DrawingPoints(4097)) { _ in })
        enum CallbackError: Error { case expected }
        XCTAssertThrowsError(try provider.withVerifiedFont(KaTeXFace.main.fontID, pointSize: size) { _ in throw CallbackError.expected })
        // A throwing callback must release the reentry guard.
        _ = try provider.withVerifiedFont(KaTeXFace.main.fontID, pointSize: size) { _ in }
        try provider.close(); try provider.close()
        XCTAssertThrowsError(try provider.withVerifiedFont(KaTeXFace.main.fontID, pointSize: size) { _ in })
        XCTAssertThrowsError(try provider.prepare(.init(profile: provider.context.layoutProfile, resources: provider.closure)))
    }

    func testCreatingThreadIsEnforcedWithoutSendableEscape() throws {
        let provider = try w24Provider()
        defer { try? provider.close() }
        var thread: pthread_t?
        // C callback receives a borrowed opaque context, joined before owner release.
        // No CTFont crosses threads and no Sendable conformance is added to the owner.
        XCTAssertEqual(pthread_create(&thread, nil, { pointer in
            let owner = Unmanaged<KaTeXFontProvider>.fromOpaque(pointer).takeUnretainedValue()
            do { try owner.close(); return UnsafeMutableRawPointer(bitPattern: 2) }
            catch ContractError.invalid(let message) where message.contains("creating thread") { return nil }
            catch { return UnsafeMutableRawPointer(bitPattern: 3) }
        }, Unmanaged.passUnretained(provider).toOpaque()), 0)
        var result: UnsafeMutableRawPointer?
        XCTAssertEqual(pthread_join(try XCTUnwrap(thread), &result), 0)
        XCTAssertNil(result)
    }
}
