import Foundation
import CoreText
import CoreGraphics
import SwiftMathDigest
import Darwin
import SwiftMathModel
import SwiftMathFontData
import SwiftMathNativeContracts
import Typography

/// Private native machinery for the forthcoming E-admitted production owner.
/// No public closure/resource label is fabricated here. CGFont never leaves this
/// creating-thread owner; a transient CTFont is only supplied synchronously.
package final class OpenTypeNativeFace {
    package let data: OpenTypeFontData
    package let ownerIdentity = UUID()
    package let creatingPhysicalThread: UInt64
    private let thread: pthread_t
    private var graphicsFont: CGFont?
    /// Bound to the pinned bytes. Resolving a CTFont again (by graphics font or
    /// by descriptor) may yield an installed font of the same PostScript name
    /// (macOS ships STIX Two Math), so the CTFont verified once is kept and
    /// every size is a copy of it.
    private let verifiedFont: CTFont
    /// The same pinned bytes as a Swift-Typography face: advances and ink (#20, M2).
    private let typography: OutlineFace
    private var active = false
    private var closed = false

    package init(bytes: Data, resource: FontResource, mathSHA256: SwiftMathModel.SHA256Digest,
                 limits: OpenTypeDecodeLimits = .init()) throws {
        guard bytes.count <= OpenTypeDecodeLimits.maximumFontBytes else { throw OpenTypeDecodeFailure.budget("font bytes") }
        // Decoding, the graphics font and the first full CT envelope/MATH check
        // depend only on the bytes, so they are done once per process.
        let face = try OpenTypeNativeFaceCache.shared.face(bytes: bytes, resource: resource, mathSHA256: mathSHA256, limits: limits) {
            let decoded = try OpenTypeFontData(bytes: Array(bytes), resource: resource, mathSHA256: mathSHA256, limits: limits)
            guard let provider = CGDataProvider(data: bytes as CFData), let cg = CGFont(provider),
                  cg.postScriptName as String? == resource.postScriptName,
                  cg.unitsPerEm == resource.unitsPerEm, cg.numberOfGlyphs == resource.glyphCount,
                  (cg.variations.map { CFDictionaryGetCount($0) } ?? 0) == 0 else {
                throw ContractError.invalid("Actual OpenType CGFont file/face/identity/configuration mismatch")
            }
            guard let descriptor = CTFontManagerCreateFontDescriptorFromData(bytes as CFData) else {
                throw ContractError.invalid("Actual OpenType font descriptor could not be created from the pinned bytes")
            }
            // Eagerly check actual full CT envelope/MATH readback before trusting this face.
            let font = CTFontCreateWithFontDescriptor(descriptor, 1000, nil)
            try Self.verify(font, size: 1000, data: decoded)
            let typography: OutlineFace
            do {
                typography = try OutlineFace(bytes: bytes, identity: SuppliedFaceIdentity(
                    sha256: resource.binarySHA256.hex, faceIndex: resource.faceIndex, postScriptName: resource.postScriptName))
            } catch {
                throw ContractError.invalid("Swift-Typography refused the admitted font: \(error)")
            }
            return (decoded, cg, font, typography)
        }
        thread = pthread_self()
        var physical: UInt64 = 0
        guard pthread_threadid_np(nil,&physical) == 0 else { throw ContractError.invalid("Missing physical creating thread") }
        creatingPhysicalThread = physical; data = face.0; graphicsFont = face.1; verifiedFont = face.2; typography = face.3
    }

    package func withFont(pointSize: DrawingPoints, providerRevision: String,
                          body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        try checkThread()
        guard !closed, !active, graphicsFont != nil,
              pointSize.value > 0, pointSize.value <= 4096 else {
            throw ContractError.invalid("Closed/reentrant OpenType font access or unrepresentable size")
        }
        active = true; defer { active = false }
        let font = CTFontCreateCopyWithAttributes(verifiedFont, pointSize.value, nil, nil)
        guard CFEqual(CTFontCopyGraphicsFont(font, nil), CTFontCopyGraphicsFont(verifiedFont, nil)) else {
            throw ContractError.invalid("Sized CTFont left the verified physical font")
        }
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
        try checkThread()
        guard !closed, !active, graphicsFont != nil else { throw ContractError.invalid("Closed/reentrant OpenType font access") }
        if let cached = OpenTypeNativeFaceCache.shared.measurements(data.resource, [glyph])?.first { return cached }
        let measured = try measureUncached(glyph)
        OpenTypeNativeFaceCache.shared.store(data.resource, [measured])
        return measured
    }

    private func measureUncached(_ glyph: GlyphID) throws -> OpenTypeGlyphMeasurement {
        let rawAdvance = try data.advance(of: glyph)
        var result: OpenTypeGlyphMeasurement?
        _ = try withFont(pointSize: DrawingPoints(1000), providerRevision: "W17.C.opentype-native-face.v1") { _ in
            result = try typographyMeasurement(glyph, rawAdvance: rawAdvance)
        }
        guard let result else { throw ContractError.invalid("OpenType measurement callback did not return") }
        return result
    }

    /// Advance and ink of one glyph from Swift-Typography, in design units. Ink is what
    /// Core Text reports: the stored `glyf` box for TrueType, the control box for CFF.
    private func typographyMeasurement(_ glyph: GlyphID, rawAdvance: FontDesignUnits) throws -> OpenTypeGlyphMeasurement {
        let outline: GlyphOutline
        do { outline = try typography.outline(glyph: glyph.rawValue) } catch {
            throw ContractError.invalid("Swift-Typography could not measure the glyph: \(error)")
        }
        guard outline.advance == rawAdvance.value else {
            throw ContractError.invalid("Swift-Typography/raw OpenType advance disagreement")
        }
        let ink = typography.storedBounds(glyph: glyph.rawValue) ?? outline.controlBounds
            ?? GlyphBounds(minX: 0, minY: 0, maxX: 0, maxY: 0)
        return try .init(glyph: glyph, advance: rawAdvance,
            inkX: FontDesignUnits(ink.minX), inkY: FontDesignUnits(ink.minY),
            inkWidth: FontDesignUnits(ink.maxX - ink.minX), inkHeight: FontDesignUnits(ink.maxY - ink.minY))
    }

    /// One synchronous verified 1000pt font use for a finite selected inventory.
    /// The CTFont never escapes or becomes a cache. Existing scalar preparation
    /// remains unchanged; a new-profile caller must authenticate membership first.
    package func measureBatch(_ glyphs: [GlyphID]) throws -> (measurements: [OpenTypeGlyphMeasurement], receipt: FontUseReceipt) {
        try checkThread()
        guard !glyphs.isEmpty, glyphs.count <= OpenTypeFontInventory.maximumPhysicalGlyphs,
              Set(glyphs).count == glyphs.count else {
            throw ContractError.invalid("Empty, duplicate or oversized OpenType measurement batch")
        }
        // CoreText observations of the pinned face are the same for every owner.
        guard !closed, !active, graphicsFont != nil else { throw ContractError.invalid("Closed/reentrant OpenType font access") }
        if let cached = OpenTypeNativeFaceCache.shared.measurements(data.resource, glyphs),
           let receipt = OpenTypeNativeFaceCache.shared.batchReceipt(data.resource) {
            return (cached, receipt)
        }
        let advances = try glyphs.map { try data.advance(of:$0) }
        var observations: [OpenTypeGlyphMeasurement] = []
        let receipt = try withFont(pointSize:DrawingPoints(1000),providerRevision:"W23.C.opentype-native-face.batch.v1") { _ in
            for (index, glyph) in glyphs.enumerated() {
                observations.append(try typographyMeasurement(glyph, rawAdvance: advances[index]))
            }
        }
        guard observations.count == glyphs.count else { throw ContractError.invalid("Incomplete OpenType batch measurement") }
        OpenTypeNativeFaceCache.shared.store(data.resource, observations, batchReceipt: receipt)
        return (observations,receipt)
    }

    package func close() throws {
        try checkThread()
        guard !active else { throw ContractError.invalid("Cannot close during OpenType native access") }
        graphicsFont = nil; closed = true
    }

    private func verify(_ font: CTFont, size: Double) throws { try Self.verify(font, size: size, data: data) }

    private static func verify(_ font: CTFont, size: Double, data: OpenTypeFontData) throws {
        let descriptor = CTFontCopyFontDescriptor(font)
        let features = CTFontDescriptorCopyAttribute(descriptor, kCTFontFeatureSettingsAttribute)
        // Nil and an actual empty feature list both mean no explicit features;
        // a different attribute type is rejected, rather than silently discarded.
        let emptyFeatures: Bool
        if let features { emptyFeatures = (features as? [Any])?.isEmpty == true }
        else { emptyFeatures = true }
        var mismatches: [String] = []
        let name = CTFontCopyPostScriptName(font) as String
        if name != data.resource.postScriptName { mismatches.append("name \(name)") }
        if CTFontGetUnitsPerEm(font) != data.resource.unitsPerEm { mismatches.append("unitsPerEm \(CTFontGetUnitsPerEm(font))") }
        if CTFontGetGlyphCount(font) != data.resource.glyphCount { mismatches.append("glyphs \(CTFontGetGlyphCount(font))") }
        if CTFontGetSize(font) != size { mismatches.append("size \(CTFontGetSize(font)) for \(size)") }
        if CTFontGetMatrix(font) != .identity { mismatches.append("matrix") }
        if (CTFontCopyVariation(font).map { CFDictionaryGetCount($0) } ?? 0) != 0 { mismatches.append("variation") }
        if !emptyFeatures { mismatches.append("features") }
        if let math = CTFontCopyTable(font, CTFontTableTag(0x4d415448), CTFontTableOptions(rawValue: 0)) {
            if !OpenTypeNativeFaceCache.shared.isVerifiedMath(math as Data, data.mathSHA256, digest: { Self.digest($0) }) {
                mismatches.append("MATH \((math as Data).count) bytes")
            }
        } else { mismatches.append("no MATH") }
        guard mismatches.isEmpty else {
            throw ContractError.invalid("Actual CTFont size/matrix/variation/features/identity/MATH envelope mismatch: " + mismatches.joined(separator: ", "))
        }
    }
    package func checkThread() throws {
        guard pthread_equal(thread, pthread_self()) != 0 else { throw ContractError.invalid("OpenType native face used outside creating physical thread") }
    }
    private static func digest(_ bytes: Data) -> String {
        Digest.hex(Digest.sha256(bytes))
    }
}

/// Process-wide record of what the pinned OpenType bytes yield natively: the
/// decoded data and graphics font, the MATH table read back through CoreText,
/// and glyph observations at 1000 points. All of it is keyed by the exact
/// bytes or their checked hashes. Failures are not cached.
private final class OpenTypeNativeFaceCache: @unchecked Sendable {
    static let shared = OpenTypeNativeFaceCache()
    private struct FaceKey: Hashable { let bytes: Data; let resource: FontResource; let mathSHA256: SwiftMathModel.SHA256Digest; let entries: Int }
    private struct GlyphKey: Hashable { let resource: FontResource; let glyph: GlyphID }
    private let lock = NSLock()
    private var faces: [FaceKey: (OpenTypeFontData, CGFont, CTFont, OutlineFace)] = [:]
    private var verifiedMath: [SwiftMathModel.SHA256Digest: [UInt8]] = [:]
    private var glyphs: [GlyphKey: OpenTypeGlyphMeasurement] = [:]
    private var receipts: [FontResource: FontUseReceipt] = [:]

    func face(bytes: Data, resource: FontResource, mathSHA256: SwiftMathModel.SHA256Digest, limits: OpenTypeDecodeLimits,
              make: () throws -> (OpenTypeFontData, CGFont, CTFont, OutlineFace)) throws -> (OpenTypeFontData, CGFont, CTFont, OutlineFace) {
        let key = FaceKey(bytes: bytes, resource: resource, mathSHA256: mathSHA256, entries: limits.entries)
        lock.lock()
        if let cached = faces[key] { lock.unlock(); return cached }
        lock.unlock()
        let made = try make()
        lock.lock(); faces[key] = made; lock.unlock()
        return made
    }

    /// The MATH table bytes are hashed once; later readbacks must equal them.
    /// The table data Core Text returns may not own its bytes (they can belong
    /// to a font that is later freed), so an owned copy is kept.
    func isVerifiedMath(_ math: Data, _ expected: SwiftMathModel.SHA256Digest, digest: (Data) -> String) -> Bool {
        lock.lock()
        let known = verifiedMath[expected]
        lock.unlock()
        if let known { return math.elementsEqual(known) }
        let owned = [UInt8](math)
        guard digest(Data(owned)) == expected.hex else { return false }
        lock.lock(); verifiedMath[expected] = owned; lock.unlock()
        return true
    }

    /// All of the glyphs' observations, or nil if any is not known yet.
    func measurements(_ resource: FontResource, _ requested: [GlyphID]) -> [OpenTypeGlyphMeasurement]? {
        lock.lock(); defer { lock.unlock() }
        var out: [OpenTypeGlyphMeasurement] = []
        out.reserveCapacity(requested.count)
        for glyph in requested {
            guard let known = glyphs[GlyphKey(resource: resource, glyph: glyph)] else { return nil }
            out.append(known)
        }
        return out
    }

    func batchReceipt(_ resource: FontResource) -> FontUseReceipt? {
        lock.lock(); defer { lock.unlock() }
        return receipts[resource]
    }

    func store(_ resource: FontResource, _ measured: [OpenTypeGlyphMeasurement], batchReceipt: FontUseReceipt? = nil) {
        lock.lock(); defer { lock.unlock() }
        for value in measured { glyphs[GlyphKey(resource: resource, glyph: value.glyph)] = value }
        if let batchReceipt { receipts[resource] = batchReceipt }
    }
}
