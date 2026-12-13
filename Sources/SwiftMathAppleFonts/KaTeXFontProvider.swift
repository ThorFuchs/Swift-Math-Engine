import Foundation
import CoreText
import CoreGraphics
import SwiftMathDigest
import Darwin
import SwiftMathModel
import SwiftMathFontData
import SwiftMathNativeContracts
import SwiftMathKaTeXResources
import SwiftMathOpenTypeResources

/// Serial, creating-thread owner. Never registers fonts or resolves a system name.
/// Retains verified graphics fonts; transient CTFonts remain inside synchronous callbacks.
package final class KaTeXFontProvider: NativeFontAccess, MathResourcePreparing {
    package static let w24Revision = "W24.C.katex-provider.everyday.v1"
    package let context: KaTeXPreparationContext
    package var producerRevision: String {
        Self.w24Revision
    }
    package let closure: FontClosure
    package let metrics: PreparedKaTeXMetrics
    private let owner: pthread_t
    private var fonts: [FontID: CGFont]
    private var active = false
    private var closed = false

    fileprivate struct Inventory: Decodable {
        let schemaVersion: Int
        let revision, commit, profile: String
        let files: [Entry]
        struct Entry: Decodable { let path: String; let bytes: Int; let sha256: String }
    }

    package init(context: KaTeXPreparationContext, selection suppliedSelection: FontStyleSelection? = nil,
                operatorSelection: OperatorDelimiterSelection? = nil, tableSelection: TableSelection? = nil,
                authoringSelection: AuthoringSelection? = nil, featureSelection: FeatureSelection? = nil) throws {
        self.context = context
        owner = pthread_self()
        // The prepared closure, metrics and graphics fonts are a pure function
        // of these inputs; an owner built from equal inputs reuses them.
        let inputs = KaTeXPreparationInputs(context: context, selection: suppliedSelection, operatorSelection: operatorSelection,
            tableSelection: tableSelection, authoringSelection: authoringSelection, featureSelection: featureSelection)
        if let prepared = KaTeXPreparationCache.shared.lookup(inputs) {
            closure = prepared.closure; metrics = prepared.metrics; fonts = prepared.fonts
            return
        }
        let selection = suppliedSelection ?? operatorSelection?.fontStyle
        guard let operatorSelection, operatorSelection.fontStyle == selection else {
            throw ContractError.invalid("Operator preparation requires its matching explicit finite selection")
        }
        guard let selection else {
            throw ContractError.invalid("Font preparation requires exact explicit selection")
        }
        guard let tableSelection, tableSelection.registry == operatorSelection.registry,
              tableSelection.environments.allSatisfy({ context.admitsTableEnvironment($0) }) else {
            throw ContractError.invalid("Table preparation requires matching finite table/operator authority")
        }
        try context.validateFeatureSelection(featureSelection, registry: tableSelection.registry)
        try context.validateAuthoringSelection(authoringSelection, registry: tableSelection.registry)
        guard !selection.recipes.isEmpty else { throw ContractError.invalid("Font preparation needs selected finite recipes") }
        for recipe in selection.recipes where recipe.nativeGap == nil { _ = try KaTeXMetrics.fontStyleCharacter(recipe) }
        guard !operatorSelection.glyphRecipes.isEmpty else { throw ContractError.invalid("Operator preparation needs E-selected glyph recipes") }
        for recipe in operatorSelection.glyphRecipes { _ = try KaTeXMetrics.operatorCharacter(recipe) }
        let faces = KaTeXMetrics.preparationFaces(context: context, selection: selection, operatorSelection: operatorSelection)
        // Verified bytes, graphics fonts and CoreText observations are immutable
        // per pinned face and are shared by every owner in the process. Each
        // owner still checks every scalar against its own expected advances.
        let cache = KaTeXFaceCache.shared
        try cache.checkInventory()
        let inventoryHash = KaTeXFaceCache.inventoryHash
        var native: [FontID: CGFont] = [:]
        var resources: [FontResource] = []
        for face in faces {
            let verified = try cache.face(face)
            resources.append(verified.resource); native[face.fontID] = verified.graphicsFont
        }
        closure = try FontClosure(resolution: .katexCompatibility(commit: EngineContract.katexCommit,
            inventorySHA256: SHA256Digest(inventoryHash)), fonts: resources, stage: .observed)
        metrics = try KaTeXObservedPreparation.metrics(context: context, closure: closure, selection: selection,
            operatorSelection: operatorSelection, tableSelection: tableSelection, authoringSelection: authoringSelection,
            featureSelection: featureSelection) { face, scalars in try cache.observed(face, scalars: scalars) }
        fonts = native
        KaTeXPreparationCache.shared.store(inputs, .init(closure: closure, metrics: metrics, fonts: native))
    }

    package func prepare(_ request: ResourcePreparationRequest) throws -> ResourcePreparationOutcome {
        try checkContext()
        guard !closed, !active else { throw ContractError.invalid("Closed/reentrant KaTeX preparation") }
        guard request.profile == context.layoutProfile, request.resources == closure else {
            return .unsupported([.init(code: .resourceMismatch, severity: .error, component: .resources,
                sourceProfile: context.sourceProfile, message: "Provider requires its explicit preparation context/profile and exact observed closure")])
        }
        return .prepared(try .init(request: request, providerRevision: producerRevision))
    }


    /// The text faces of the one grammar's text, each with its measured blank.
    package func prepareSharedV12TextSpaces() throws -> PreparedStyledTextSpaces {
        try checkContext()
        guard !closed, !active else { throw ContractError.invalid("Closed/reentrant KaTeX preparation") }
        return try KaTeXObservedPreparation.sharedTextSpaces(closure: closure) { face, scalars in
            guard fonts[face.fontID] != nil else { throw ContractError.invalid("Unknown KaTeX text face") }
            return try KaTeXFaceCache.shared.observed(face, scalars: scalars)
        }
    }

    package func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
                                 body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        try checkContext()
        guard !closed, !active, pointSize.value > 0, pointSize.value <= 4096,
              let cg = fonts[id], let expected = closure.fonts.first(where: { $0.id == id }) else {
            throw ContractError.invalid("Closed/reentrant/unknown KaTeX font or unsupported point size")
        }
        active = true
        defer { active = false }
        let ct = CTFontCreateWithGraphicsFont(cg, pointSize.value, nil, nil)
        try Self.verify(ct, expected: expected, size: pointSize.value)
        let actual = try FontResource(id: id, binarySHA256: expected.binarySHA256, faceIndex: 0,
            postScriptName: CTFontCopyPostScriptName(ct) as String, glyphCount: UInt32(CTFontGetGlyphCount(ct)),
            unitsPerEm: UInt16(CTFontGetUnitsPerEm(ct)))
        let receipt = try FontUseReceipt(requested: expected, actual: actual, requestedSize: pointSize,
            actualSize: DrawingPoints(CTFontGetSize(ct)), providerRevision: producerRevision)
        try body(ct)
        return receipt
    }

    package func close() throws {
        try checkContext()
        guard !active else { throw ContractError.invalid("Cannot close during a KaTeX font callback") }
        fonts.removeAll(); closed = true
    }
    private func checkContext() throws {
        guard pthread_equal(owner, pthread_self()) != 0 else {
            throw ContractError.invalid("KaTeX provider used outside its creating thread")
        }
    }
    fileprivate static func digest(_ data: Data) -> String {
        Digest.hex(Digest.sha256(data))
    }
    fileprivate static func verify(_ font: CTFont, expected: FontResource, size: Double) throws {
        guard CTFontCopyPostScriptName(font) as String == expected.postScriptName,
              CTFontGetGlyphCount(font) == expected.glyphCount, CTFontGetUnitsPerEm(font) == expected.unitsPerEm,
              CTFontGetSize(font) == size,
              (CTFontCopyVariation(font).map { CFDictionaryGetCount($0) } ?? 0) == 0,
              CTFontDescriptorCopyAttribute(CTFontCopyFontDescriptor(font), kCTFontFeatureSettingsAttribute) == nil else {
            throw ContractError.invalid("Actual KaTeX CTFont identity/settings mismatch")
        }
    }
}

/// Process-wide, lazily filled record of the pinned KaTeX faces: inventory,
/// verified bytes, graphics fonts and CoreText observations at 1000 points.
/// Everything here is derived from the hash-checked pinned files, so it is
/// the same for every owner. Failures are not cached.
private final class KaTeXFaceCache: @unchecked Sendable {
    static let shared = KaTeXFaceCache()
    static let inventoryHash = "58781d8b4422cc7a63f0abab0f833c67f586aadbd8d9b9d8a15ea98150c416bc"
    struct Face { let resource: FontResource; let graphicsFont: CGFont; let font: CTFont }
    struct Observation { let glyph: CGGlyph; let advance: CGSize; let ink: CGRect }
    private let lock = NSLock()
    private var inventory: KaTeXFontProvider.Inventory?
    private var faces: [KaTeXFace: Face] = [:]
    private var observed: [KaTeXFace: [UInt32: Observation]] = [:]

    private func loadInventory() throws -> KaTeXFontProvider.Inventory {
        if let inventory { return inventory }
        let data = try Data(contentsOf: KaTeXFontAssets.inventoryURL)
        guard KaTeXFontProvider.digest(data) == Self.inventoryHash else {
            throw ContractError.invalid("KaTeX font inventory hash mismatch")
        }
        let decoded = try JSONDecoder().decode(KaTeXFontProvider.Inventory.self, from: data)
        guard decoded.schemaVersion == 1, decoded.revision == KaTeXFontAssets.revision,
              decoded.commit == EngineContract.katexCommit, decoded.profile == LayoutProfile.katex019.rawValue else {
            throw ContractError.invalid("KaTeX font inventory identity mismatch")
        }
        inventory = decoded
        return decoded
    }

    private func loadFace(_ face: KaTeXFace) throws -> Face {
        if let cached = faces[face] { return cached }
        let data: Data, sha256: String, postScriptName: String
        if face == .stixFallback {
            // The fixed fallback face, pinned to the STIX Two Math binary.
            data = try OpenTypeMathResources.stixData()
            sha256 = KaTeXFallback.fontSHA256; postScriptName = KaTeXFallback.postScriptName
            guard KaTeXFontProvider.digest(data) == sha256 else {
                throw ContractError.invalid("KaTeX fallback font hash mismatch")
            }
        } else {
            let inventory = try loadInventory()
            guard let entry = inventory.files.first(where: { $0.path == "Fonts/" + face.fileName }),
                  let url = KaTeXFontAssets.fontURL(fileName: face.fileName) else {
                throw ContractError.invalid("Missing exact KaTeX face: " + face.rawValue)
            }
            data = try Data(contentsOf: url)
            guard data.count == entry.bytes, KaTeXFontProvider.digest(data) == entry.sha256 else {
                throw ContractError.invalid("KaTeX font binary hash/size mismatch")
            }
            sha256 = entry.sha256; postScriptName = "KaTeX_" + face.rawValue
        }
        // SFNTIdentity reads TrueType only; the CFF fallback face has its pinned counts.
        let sfnt: (unitsPerEm: UInt16, glyphCount: UInt16)
        if face == .stixFallback {
            let pinned = try OpenTypeMathContract.stixFont()
            sfnt = (pinned.unitsPerEm, UInt16(pinned.glyphCount))
        } else {
            let identity = try SFNTIdentity(bytes: Array(data))
            sfnt = (identity.unitsPerEm, identity.glyphCount)
        }
        guard let provider = CGDataProvider(data: data as CFData), let cg = CGFont(provider),
              cg.postScriptName as String? == postScriptName,
              cg.unitsPerEm == sfnt.unitsPerEm, cg.numberOfGlyphs == sfnt.glyphCount,
              (cg.variations.map { CFDictionaryGetCount($0) } ?? 0) == 0 else {
            throw ContractError.invalid("KaTeX native face/configuration mismatch")
        }
        let resource = try FontResource(id: face.fontID, binarySHA256: SHA256Digest(sha256),
            faceIndex: 0, postScriptName: postScriptName,
            glyphCount: UInt32(sfnt.glyphCount), unitsPerEm: sfnt.unitsPerEm)
        // Observe native outlines at 1000 drawing points; freeze ink in em units.
        let ct = CTFontCreateWithGraphicsFont(cg, 1000, nil, nil)
        try KaTeXFontProvider.verify(ct, expected: resource, size: 1000)
        let value = Face(resource: resource, graphicsFont: cg, font: ct)
        faces[face] = value
        return value
    }

    func checkInventory() throws {
        lock.lock(); defer { lock.unlock() }
        _ = try loadInventory()
    }

    func face(_ face: KaTeXFace) throws -> Face {
        lock.lock(); defer { lock.unlock() }
        return try loadFace(face)
    }

    /// Observations for BMP scalars; a scalar without a glyph has glyph 0.
    func observations(_ face: KaTeXFace, scalars: [UInt32]) throws -> [UInt32: Observation] {
        lock.lock(); defer { lock.unlock() }
        let font = try loadFace(face).font
        var known = observed[face] ?? [:]
        for scalar in scalars where known[scalar] == nil && scalar <= 0xffff {
            var character = UniChar(scalar), glyph = CGGlyph(0)
            guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1), glyph != 0 else {
                known[scalar] = Observation(glyph: 0, advance: .zero, ink: .null)
                continue
            }
            var advance = CGSize.zero
            CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &advance, 1)
            let ink = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &glyph, nil, 1)
            known[scalar] = Observation(glyph: glyph, advance: advance, ink: ink)
        }
        observed[face] = known
        return known
    }

    /// The same observations in design units, as the portable preparation reads them.
    func observed(_ face: KaTeXFace, scalars: [UInt32]) throws -> [UInt32: ObservedGlyph] {
        let units = try self.face(face).resource.unitsPerEm
        let scale = Double(units) / 1000
        return try observations(face, scalars: scalars).mapValues { o in
            guard o.glyph != 0 else { return .missing }
            let ink = o.ink.isNull ? nil : (Double(o.ink.minX) * scale, Double(o.ink.minY) * scale,
                                            Double(o.ink.width) * scale, Double(o.ink.height) * scale)
            return ObservedGlyph(glyph: o.glyph, advance: Double(o.advance.width) * scale, ink: ink)
        }
    }
}

private struct KaTeXPreparationInputs: Equatable {
    let context: KaTeXPreparationContext
    let selection: FontStyleSelection?
    let operatorSelection: OperatorDelimiterSelection?
    let tableSelection: TableSelection?
    let authoringSelection: AuthoringSelection?
    let featureSelection: FeatureSelection?
}

/// A few recent successful preparations. Selections from one shared registry
/// share storage, so comparing them is cheap.
private final class KaTeXPreparationCache: @unchecked Sendable {
    struct Prepared { let closure: FontClosure; let metrics: PreparedKaTeXMetrics; let fonts: [FontID: CGFont] }
    static let shared = KaTeXPreparationCache()
    private let lock = NSLock()
    private var entries: [(KaTeXPreparationInputs, Prepared)] = []

    func lookup(_ inputs: KaTeXPreparationInputs) -> Prepared? {
        lock.lock(); defer { lock.unlock() }
        return entries.first(where: { $0.0 == inputs })?.1
    }

    func store(_ inputs: KaTeXPreparationInputs, _ prepared: Prepared) {
        lock.lock(); defer { lock.unlock() }
        guard !entries.contains(where: { $0.0 == inputs }) else { return }
        entries.append((inputs, prepared))
        if entries.count > 32 { entries.removeFirst() }
    }
}
