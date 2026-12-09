import Foundation
import CoreText
import CoreGraphics
import SwiftMathDigest
import Darwin
import SwiftMathModel
import SwiftMathFontData
import SwiftMathNativeContracts

/// Private native machinery for the forthcoming E-admitted production owner.
/// No public closure/resource label is fabricated here. CGFont never leaves this
/// creating-thread owner; a transient CTFont is only supplied synchronously.
package final class OpenTypeNativeFace {
    package let data: OpenTypeFontData
    package let ownerIdentity = UUID()
    package let creatingPhysicalThread: UInt64
    private let thread: pthread_t
    private var graphicsFont: CGFont?
    private var active = false
    private var closed = false

    package init(bytes: Data, resource: FontResource, mathSHA256: SwiftMathModel.SHA256Digest,
                 limits: OpenTypeDecodeLimits = .init()) throws {
        guard bytes.count <= OpenTypeDecodeLimits.maximumFontBytes else { throw OpenTypeDecodeFailure.budget("font bytes") }
        let decoded = try OpenTypeFontData(bytes: Array(bytes), resource: resource, mathSHA256: mathSHA256, limits: limits)
        guard let provider = CGDataProvider(data: bytes as CFData), let cg = CGFont(provider),
              cg.postScriptName as String? == resource.postScriptName,
              cg.unitsPerEm == resource.unitsPerEm, cg.numberOfGlyphs == resource.glyphCount,
              (cg.variations.map { CFDictionaryGetCount($0) } ?? 0) == 0 else {
            throw ContractError.invalid("Actual OpenType CGFont file/face/identity/configuration mismatch")
        }
        thread = pthread_self()
        var physical: UInt64 = 0
        guard pthread_threadid_np(nil,&physical) == 0 else { throw ContractError.invalid("Missing physical creating thread") }
        creatingPhysicalThread = physical; data = decoded; graphicsFont = cg
        // Eagerly check actual full CT envelope/MATH readback before trusting this owner.
        let font = CTFontCreateWithGraphicsFont(cg, 1000, nil, nil)
        try verify(font, size: 1000)
    }

    package func withFont(pointSize: DrawingPoints, providerRevision: String,
                          body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        try checkThread()
        guard !closed, !active, let cg = graphicsFont,
              pointSize.value > 0, pointSize.value <= 4096 else {
            throw ContractError.invalid("Closed/reentrant OpenType font access or unrepresentable size")
        }
        active = true; defer { active = false }
        let font = CTFontCreateWithGraphicsFont(cg, pointSize.value, nil, nil)
        try verify(font, size: pointSize.value)
        let actual = try FontResource(id: data.resource.id, binarySHA256: data.resource.binarySHA256,
            faceIndex: 0, postScriptName: CTFontCopyPostScriptName(font) as String,
            glyphCount: UInt32(CTFontGetGlyphCount(font)), unitsPerEm: UInt16(CTFontGetUnitsPerEm(font)))
        let receipt = try FontUseReceipt(requested: data.resource, actual: actual, requestedSize: pointSize,
            actualSize: DrawingPoints(CTFontGetSize(font)), providerRevision: providerRevision)
        do {
            try body(font) // One nonescaping call only, after checks/receipt construction.
            return receipt
        } catch {
            graphicsFont = nil; closed = true
            throw error
        }
    }

    package func measure(_ glyph: GlyphID) throws -> OpenTypeGlyphMeasurement {
        let rawAdvance = try data.advance(of: glyph)
        var result: OpenTypeGlyphMeasurement?
        _ = try withFont(pointSize: DrawingPoints(1000), providerRevision: "W17.C.opentype-native-face.v1") { font in
            var native = CGGlyph(glyph.rawValue), advance = CGSize.zero
            CTFontGetAdvancesForGlyphs(font, .horizontal, &native, &advance, 1)
            let ink = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &native, nil, 1)
            let scale = Double(data.resource.unitsPerEm) / Double(CTFontGetSize(font))
            let observed = Double(advance.width) * scale
            guard observed.isFinite, abs(observed - rawAdvance.value) <= 0.00001,
                  advance.height == 0, [ink.minX, ink.minY, ink.width, ink.height].allSatisfy(\.isFinite),
                  !ink.isNull, !ink.isInfinite else {
                throw ContractError.invalid("Native/raw OpenType advance or outline disagreement")
            }
            result = try .init(glyph: glyph, advance: rawAdvance,
                inkX: FontDesignUnits(Double(ink.minX) * scale), inkY: FontDesignUnits(Double(ink.minY) * scale),
                inkWidth: FontDesignUnits(Double(ink.width) * scale), inkHeight: FontDesignUnits(Double(ink.height) * scale))
        }
        guard let result else { throw ContractError.invalid("OpenType measurement callback did not return") }
        return result
    }

    /// One synchronous verified 1000pt font use for a finite selected inventory.
    /// The CTFont never escapes or becomes a cache. Existing scalar preparation
    /// remains unchanged; a new-profile caller must authenticate membership first.
    package func measureBatch(_ glyphs: [GlyphID]) throws -> (measurements: [OpenTypeGlyphMeasurement], receipt: FontUseReceipt) {
        try checkThread()
        guard !glyphs.isEmpty, glyphs.count <= OpenTypeW23FontInventory.maximumPhysicalGlyphs,
              Set(glyphs).count == glyphs.count else {
            throw ContractError.invalid("Empty, duplicate or oversized OpenType measurement batch")
        }
        let advances = try glyphs.map { try data.advance(of:$0) }
        var observations: [OpenTypeGlyphMeasurement] = []
        let receipt = try withFont(pointSize:DrawingPoints(1000),providerRevision:"W23.C.opentype-native-face.batch.v1") { font in
            let scale = Double(data.resource.unitsPerEm)/Double(CTFontGetSize(font))
            for (index,glyph) in glyphs.enumerated() {
                var native = CGGlyph(glyph.rawValue), advance = CGSize.zero
                CTFontGetAdvancesForGlyphs(font,.horizontal,&native,&advance,1)
                let ink = CTFontGetBoundingRectsForGlyphs(font,.horizontal,&native,nil,1)
                let observed = Double(advance.width)*scale, rawAdvance = advances[index]
                guard observed.isFinite, abs(observed-rawAdvance.value) <= 0.00001,
                      advance.height == 0, [ink.minX,ink.minY,ink.width,ink.height].allSatisfy(\.isFinite),
                      !ink.isNull, !ink.isInfinite else {
                    throw ContractError.invalid("Native/raw OpenType batch advance or outline disagreement")
                }
                observations.append(try .init(glyph:glyph,advance:rawAdvance,
                    inkX:FontDesignUnits(Double(ink.minX)*scale),inkY:FontDesignUnits(Double(ink.minY)*scale),
                    inkWidth:FontDesignUnits(Double(ink.width)*scale),inkHeight:FontDesignUnits(Double(ink.height)*scale)))
            }
        }
        guard observations.count == glyphs.count else { throw ContractError.invalid("Incomplete OpenType batch measurement") }
        return (observations,receipt)
    }

    package func close() throws {
        try checkThread()
        guard !active else { throw ContractError.invalid("Cannot close during OpenType native access") }
        graphicsFont = nil; closed = true
    }

    private func verify(_ font: CTFont, size: Double) throws {
        let descriptor = CTFontCopyFontDescriptor(font)
        let features = CTFontDescriptorCopyAttribute(descriptor, kCTFontFeatureSettingsAttribute)
        // Nil and an actual empty feature list both mean no explicit features;
        // a different attribute type is rejected, rather than silently discarded.
        let emptyFeatures: Bool
        if let features { emptyFeatures = (features as? [Any])?.isEmpty == true }
        else { emptyFeatures = true }
        guard CTFontCopyPostScriptName(font) as String == data.resource.postScriptName,
              CTFontGetUnitsPerEm(font) == data.resource.unitsPerEm,
              CTFontGetGlyphCount(font) == data.resource.glyphCount,
              CTFontGetSize(font) == size, CTFontGetMatrix(font) == .identity,
              (CTFontCopyVariation(font).map { CFDictionaryGetCount($0) } ?? 0) == 0,
              emptyFeatures,
              let math = CTFontCopyTable(font, CTFontTableTag(0x4d415448), CTFontTableOptions(rawValue: 0)),
              Self.digest(math as Data) == data.mathSHA256.hex else {
            throw ContractError.invalid("Actual CTFont size/matrix/variation/features/identity/MATH envelope mismatch")
        }
    }
    package func checkThread() throws {
        guard pthread_equal(thread, pthread_self()) != 0 else { throw ContractError.invalid("OpenType native face used outside creating physical thread") }
    }
    private static func digest(_ bytes: Data) -> String {
        Digest.hex(Digest.sha256(bytes))
    }
}
