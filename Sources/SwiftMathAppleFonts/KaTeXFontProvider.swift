import Foundation
import CoreText
import CoreGraphics
import SwiftMathDigest
import Darwin
import SwiftMathModel
import SwiftMathFontData
import SwiftMathNativeContracts
import SwiftMathKaTeXResources

/// Serial, creating-thread owner. Never registers fonts or resolves a system name.
/// Retains verified graphics fonts; transient CTFonts remain inside synchronous callbacks.
package final class KaTeXFontProvider: NativeFontAccess, MathResourcePreparing {
    package static let revision = "W01.C.katex-provider.v1"
    package static let w24Revision = "W24.C.katex-provider.everyday.v1"
    package static let w23Revision = "W23.C.katex-provider.common.v1"
    package static let w23RawDataRevision = "W23.C.katex-provider.raw-data-literal.v1"
    package static let greekRevision = "W07.C.katex-provider.v2"
    package static let symbolsRevision = "W08.C.katex-provider.v3"
    package static let fontStylesRevision = "W09.C.katex-provider.v4"
    package static let operatorDelimiterRevision = "W10.C.katex-provider.v5"
    package static let tableRevision = "W13.C.katex-provider.tables.v1"
    package static let tableStretchRevision = "W13.C.katex-provider.tables.v2"
    package static let authoringRevision = "W14.C.katex-provider.authoring.v1"
    package static let authoringStretchRevision = "W14.C.katex-provider.authoring-stretch.v1"
    package static let featuresRevision = "W16.C.katex-provider.features.v1"
    package static let featuresDotlessRevision = "W16.C.katex-provider.features-dotless.v1"
    package static let featuresStretchDotlessRevision = "W18.C.katex-provider.features-stretch-dotless.v1"
    package static let featuresStretchDotlessV2Revision = "W18.C.katex-provider.features-stretch-dotless.v2"
    package static let featuresDisplayDotlessRevision = "W18.C.katex-provider.features-display-dotless.v1"
    package static let featuresDisplayDotlessV2Revision = "W18.C.katex-provider.features-display-dotless.v2"
    package let context: KaTeXPreparationContext
    package var producerRevision: String {
        context == .w24EverydaySource ? Self.w24Revision : context == .w23RawDataLiteral ? Self.w23RawDataRevision : context == .w23CommonSource ? Self.w23Revision : (context == .featuresConvergenceDotless || context == .featuresEmptyFractions) ? "W19.E.katex-provider.convergence.v1" : context == .featuresDisplayDotlessV2 ? Self.featuresDisplayDotlessV2Revision : context == .featuresStretchDotlessV2 ? Self.featuresStretchDotlessV2Revision : context.usesCompatibilityDisplayContract ? Self.featuresDisplayDotlessRevision : context.usesCompatibilityStretchContract ? Self.featuresStretchDotlessRevision : context.usesFeatureDotlessContract ? Self.featuresDotlessRevision : context.usesFeatureContract ? Self.featuresRevision : context.usesAuthoringStretchContract ? Self.authoringStretchRevision : context.usesAuthoringContract ? Self.authoringRevision : context.usesTableStretchContract ? Self.tableStretchRevision : context.usesTableContract ? Self.tableRevision : context.usesOperatorDelimiterContract ? Self.operatorDelimiterRevision : context.usesFontStyleContract ? Self.fontStylesRevision : context.usesSymbolContract ? Self.symbolsRevision : (context == .legacy ? Self.revision : Self.greekRevision)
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

    package init(context: KaTeXPreparationContext = .legacy, selection suppliedSelection: FontStyleSelection? = nil,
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
        guard context.usesOperatorDelimiterContract == (operatorSelection != nil),
              operatorSelection == nil || operatorSelection?.fontStyle == selection else {
            throw ContractError.invalid("Operator preparation requires its matching explicit finite selection")
        }
        guard context.usesFontStyleContract == (selection != nil) else {
            throw ContractError.invalid("Font preparation requires exact explicit selection; old contexts prohibit it")
        }
        guard context.usesTableContract == (tableSelection != nil),
              tableSelection == nil || (tableSelection?.registry == operatorSelection?.registry &&
                tableSelection?.environments.allSatisfy({ context.admitsTableEnvironment($0) }) == true) else {
            throw ContractError.invalid("Table preparation requires matching finite table/operator authority")
        }
        try context.validateFeatureSelection(featureSelection, registry: tableSelection?.registry)
        try context.validateAuthoringSelection(authoringSelection, registry: tableSelection?.registry)
        if let selection {
            guard !selection.recipes.isEmpty else { throw ContractError.invalid("Font preparation needs selected finite recipes") }
            for recipe in selection.recipes where recipe.nativeGap == nil { _ = try KaTeXMetrics.fontStyleCharacter(recipe) }
        }
        if let operatorSelection {
            guard !operatorSelection.glyphRecipes.isEmpty else { throw ContractError.invalid("Operator preparation needs E-selected glyph recipes") }
            for recipe in operatorSelection.glyphRecipes { _ = try KaTeXMetrics.operatorCharacter(recipe) }
        }
        let faces = KaTeXMetrics.preparationFaces(context: context, selection: selection, operatorSelection: operatorSelection)
        // Verified bytes, graphics fonts and CoreText observations are immutable
        // per pinned face and are shared by every owner in the process. Each
        // owner still checks every scalar against its own expected advances.
        let cache = KaTeXFaceCache.shared
        try cache.checkInventory()
        let inventoryHash = KaTeXFaceCache.inventoryHash
        var native: [FontID: CGFont] = [:]
        var resources: [FontResource] = []
        var prepared: [KaTeXFace: [UInt32: PreparedKaTeXGlyph]] = [:]
        for face in faces {
            let verified = try cache.face(face)
            let scalars = KaTeXMetrics.preparationScalars(face: face, context: context, selection: selection, operatorSelection: operatorSelection)
            let observed = try cache.observations(face, scalars: scalars.filter { $0 <= 0xffff })
            var glyphs: [UInt32: PreparedKaTeXGlyph] = [:]
            for scalar in scalars {
                let expectedAdvance = context.usesFontStyleContract
                    ? KaTeXMetrics.physicalAdvance(scalar, face: face)
                    : KaTeXMetrics.character(scalar, face: face)?.advance
                guard scalar <= 0xffff, let expectedAdvance, let observation = observed[scalar] else {
                    throw ContractError.invalid("Unprepared scalar")
                }
                guard observation.glyph != 0 else {
                    throw ContractError.invalid("Pinned font has missing glyph")
                }
                guard abs(observation.advance.width / 1000 - expectedAdvance) <= (context.usesFontStyleContract ? 0.000001 : 0.0011) else {
                    throw ContractError.invalid("Pinned TeX/native advance mismatch: \(face.rawValue)/\(scalar)")
                }
                let ink = observation.ink
                glyphs[scalar] = try .init(glyph: .init(rawValue: observation.glyph), inkX: ink.minX / 1000,
                    inkY: ink.minY / 1000, inkWidth: ink.width / 1000, inkHeight: ink.height / 1000)
            }
            resources.append(verified.resource); native[face.fontID] = verified.graphicsFont; prepared[face] = glyphs
        }
        closure = try FontClosure(resolution: .katexCompatibility(commit: EngineContract.katexCommit,
            inventorySHA256: SHA256Digest(inventoryHash)), fonts: resources, stage: .observed)
        metrics = try PreparedKaTeXMetrics(closure: closure, glyphs: prepared, context: context, selection: selection, operatorSelection: operatorSelection, tableSelection: tableSelection, authoringSelection: authoringSelection, featureSelection: featureSelection)
        fonts = native
        KaTeXPreparationCache.shared.store(inputs, .init(closure: closure, metrics: metrics, fonts: native))
    }

    package func prepare(_ request: ResourcePreparationRequest) throws -> ResourcePreparationOutcome {
        try checkContext()
        guard !closed, !active else { throw ContractError.invalid("Closed/reentrant KaTeX preparation") }
        guard request.profile == context.layoutProfile, request.resources == closure else {
            return .unsupported([.init(code: .resourceMismatch, severity: .error, backend: .resources,
                sourceProfile: context == .w24EverydaySource ? context.sourceProfile : .katex019, message: "Provider requires its explicit preparation context/profile and exact observed closure")])
        }
        return .prepared(try .init(request: request, providerRevision: producerRevision))
    }

    /// Measure the actual NBSP glyph in the exact verified Main-Regular face.
    /// The result is separately bound to this closure; historical preparation
    /// sets and metrics are not changed or relabelled.
    package func prepareTextSpace() throws -> PreparedTextSpace {
        guard context == .w24EverydaySource else {
            throw ContractError.invalid("Text space requires the explicit W24 pinned font closure")
        }
        return try measureTextSpace(face: .main)
    }

    /// A separate style selection: each present face receives its own actual
    /// measured blank. Missing physical faces are never replaced by another.
    package func prepareStyledTextSpaces() throws -> PreparedStyledTextSpaces { try prepareStyledTextSpaces(unicodeSelection: false) }

    package func prepareUnicodeTextSpaces() throws -> PreparedStyledTextSpaces { try prepareStyledTextSpaces(unicodeSelection: true) }

    /// Separate v8 request: measure each selected accent in its actual text face.
    package func prepareSharedV8TextSpaces() throws -> PreparedStyledTextSpaces {
        try prepareStyledTextSpaces(unicodeSelection: true, sharedV8Accents: true)
    }

    package func prepareSharedV9TextSpaces() throws -> PreparedStyledTextSpaces {
        try prepareStyledTextSpaces(unicodeSelection: true, sharedV9Accents: true)
    }

    package func prepareSharedV10TextSpaces() throws -> PreparedStyledTextSpaces {
        try prepareStyledTextSpaces(unicodeSelection: true, sharedV9Accents: true)
    }

    package func prepareSharedV11TextSpaces() throws -> PreparedStyledTextSpaces {
        try prepareStyledTextSpaces(unicodeSelection: true, sharedV9Accents: true, sharedV11Dotless: true)
    }

    package func prepareSharedV12TextSpaces() throws -> PreparedStyledTextSpaces {
        try prepareStyledTextSpaces(unicodeSelection: true, sharedV9Accents: true, sharedV11Dotless: true, sharedV12Accents: true)
    }

    private func prepareStyledTextSpaces(unicodeSelection: Bool, sharedV8Accents: Bool = false, sharedV9Accents: Bool = false, sharedV11Dotless: Bool = false, sharedV12Accents: Bool = false) throws -> PreparedStyledTextSpaces {
        guard context == .w24EverydaySource else {
            throw ContractError.invalid("Styled text needs the exact W24 font owner")
        }
        let candidates: [KaTeXFace] = [.main, .mainBold, .mainItalic, .mainBoldItalic,
                                       .sansSerif, .sansSerifBold, .sansSerifItalic, .typewriter]
        var spaces: [FontID: PreparedTextSpace] = [:]
        var allGlyphs: [FontID: [UInt32: PreparedStyledTextGlyph]] = [:]
        for face in candidates where closure.fonts.contains(where: { $0.id == face.fontID }) {
            spaces[face.fontID] = try measureTextSpace(face: face)
            var records: [UInt32: PreparedStyledTextGlyph] = [:]
            try checkContext()
            guard !closed, !active, fonts[face.fontID] != nil else {
                throw ContractError.invalid("Closed/reentrant/unknown KaTeX font or unsupported point size")
            }
            do {
                let scalars = Array(UInt32(33)...UInt32(126)) + (unicodeSelection ? [UInt32(0x00a3)] : [])
                    + (sharedV9Accents ? SharedTextUnicodeV9.accentScalars.sorted() : sharedV8Accents ? SharedTextUnicodeV8.accentScalars.sorted() : [])
                    + (sharedV11Dotless ? SharedTextUnicodeV11.dotlessScalars.sorted() : [])
                    + (sharedV12Accents ? SharedTextUnicodeV12.addedAccentScalars.sorted() : [])
                let cachedObservations = try KaTeXFaceCache.shared.observations(face, scalars: scalars.filter { $0 <= 0xffff })
                for scalar in scalars {
                    // KaTeX's pinned text-mode lookup uses Main-Italic M when
                    // these two Latin glyphs have no direct metrics. The
                    // physical glyph and its advance remain independently
                    // checked against the pinned Main-Italic font.
                    let physicalAdvance = sharedV11Dotless && face == .mainItalic ? SharedTextUnicodeV11.mainItalicPhysicalAdvance(for: scalar) : nil
                    let metricScalar: UInt32 = physicalAdvance == nil ? scalar : 77
                    guard let raw = KaTeXMetrics.character(metricScalar, face: face) else { continue }
                    guard let observation = cachedObservations[scalar], observation.glyph != 0 else { continue }
                    let glyph = observation.glyph, ink = observation.ink
                    let observed = Double(observation.advance.width / 1000)
                    guard observed.isFinite, abs((physicalAdvance ?? raw.advance) - observed) <= (physicalAdvance == nil ? 0.0011 : 0.000001),
                          !ink.isNull, !ink.isInfinite else { continue }
                    records[scalar] = try .init(font: face.fontID, scalar: scalar, glyph: .init(rawValue: glyph),
                        advanceEm: observed, inkX: Double(ink.minX / 1000), inkY: Double(ink.minY / 1000),
                        inkWidth: Double(ink.width / 1000), inkHeight: Double(ink.height / 1000), sharedV8Accent: sharedV8Accents, sharedV9Accent: sharedV9Accents, sharedV11Dotless: sharedV11Dotless, sharedV12Accents: sharedV12Accents, compatibilityMetricScalar: metricScalar)
                }
            }
            allGlyphs[face.fontID] = records
        }
        return try .init(resources: closure, spaces: spaces, glyphs: allGlyphs, unicodeSelection: unicodeSelection, sharedV8Accents: sharedV8Accents, sharedV9Accents: sharedV9Accents, sharedV11Dotless: sharedV11Dotless, sharedV12Accents: sharedV12Accents)
    }

    private func measureTextSpace(face: KaTeXFace) throws -> PreparedTextSpace {
        try checkContext()
        guard !closed, !active, fonts[face.fontID] != nil else {
            throw ContractError.invalid("Closed/reentrant/unknown KaTeX font or unsupported point size")
        }
        guard let observation = try KaTeXFaceCache.shared.observations(face, scalars: [0x00a0])[0x00a0], observation.glyph != 0 else {
            throw ContractError.invalid("Pinned text face has no NBSP glyph")
        }
        let advance = observation.advance, ink = observation.ink
        guard advance.width.isFinite, advance.width > 0, ink.isNull || (ink.width == 0 && ink.height == 0) else {
            throw ContractError.invalid("Pinned NBSP is not a positive-advance blank")
        }
        let measured = (GlyphID(rawValue: observation.glyph), Double(advance.width / 1000))
        return try PreparedTextSpace(resources: closure, font: face.fontID, glyph: measured.0, advanceEm: measured.1)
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
        let inventory = try loadInventory()
        guard let entry = inventory.files.first(where: { $0.path == "Fonts/" + face.fileName }),
              let url = KaTeXFontAssets.fontURL(fileName: face.fileName) else {
            throw ContractError.invalid("Missing exact KaTeX face: " + face.rawValue)
        }
        let data = try Data(contentsOf: url)
        guard data.count == entry.bytes, KaTeXFontProvider.digest(data) == entry.sha256 else {
            throw ContractError.invalid("KaTeX font binary hash/size mismatch")
        }
        let sfnt = try SFNTIdentity(bytes: Array(data))
        guard let provider = CGDataProvider(data: data as CFData), let cg = CGFont(provider),
              cg.postScriptName as String? == "KaTeX_" + face.rawValue,
              cg.unitsPerEm == sfnt.unitsPerEm, cg.numberOfGlyphs == sfnt.glyphCount,
              (cg.variations.map { CFDictionaryGetCount($0) } ?? 0) == 0 else {
            throw ContractError.invalid("KaTeX native face/configuration mismatch")
        }
        let resource = try FontResource(id: face.fontID, binarySHA256: SHA256Digest(entry.sha256),
            faceIndex: 0, postScriptName: "KaTeX_" + face.rawValue,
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
