import Foundation
import CoreText
import CoreGraphics
import SwiftMathDigest
import Darwin
import RhoeMathModel
import RhoeMathFontData
import RhoeMathNativeContracts
import RhoeMathKaTeXResources

/// Serial, creating-thread owner. Never registers fonts or resolves a system name.
/// Retains verified graphics fonts; transient CTFonts remain inside synchronous callbacks.
public final class KaTeXFontProvider: NativeFontAccess, MathResourcePreparing {
    public static let revision = "W01.C.katex-provider.v1"
    public static let w24Revision = "W24.C.katex-provider.everyday.v1"
    public static let w23Revision = "W23.C.katex-provider.common.v1"
    public static let w23RawDataRevision = "W23.C.katex-provider.raw-data-literal.v1"
    public static let greekRevision = "W07.C.katex-provider.v2"
    public static let symbolsRevision = "W08.C.katex-provider.v3"
    public static let fontStylesRevision = "W09.C.katex-provider.v4"
    public static let operatorDelimiterRevision = "W10.C.katex-provider.v5"
    public static let tableRevision = "W13.C.katex-provider.tables.v1"
    public static let tableStretchRevision = "W13.C.katex-provider.tables.v2"
    public static let authoringRevision = "W14.C.katex-provider.authoring.v1"
    public static let authoringStretchRevision = "W14.C.katex-provider.authoring-stretch.v1"
    public static let featuresRevision = "W16.C.katex-provider.features.v1"
    public static let featuresDotlessRevision = "W16.C.katex-provider.features-dotless.v1"
    public static let featuresStretchDotlessRevision = "W18.C.katex-provider.features-stretch-dotless.v1"
    public static let featuresStretchDotlessV2Revision = "W18.C.katex-provider.features-stretch-dotless.v2"
    public static let featuresDisplayDotlessRevision = "W18.C.katex-provider.features-display-dotless.v1"
    public static let featuresDisplayDotlessV2Revision = "W18.C.katex-provider.features-display-dotless.v2"
    public let context: KaTeXPreparationContext
    public var producerRevision: String {
        context == .w24EverydaySource ? Self.w24Revision : context == .w23RawDataLiteral ? Self.w23RawDataRevision : context == .w23CommonSource ? Self.w23Revision : (context == .featuresConvergenceDotless || context == .featuresEmptyFractions) ? "W19.E.katex-provider.convergence.v1" : context == .featuresDisplayDotlessV2 ? Self.featuresDisplayDotlessV2Revision : context == .featuresStretchDotlessV2 ? Self.featuresStretchDotlessV2Revision : context.usesCompatibilityDisplayContract ? Self.featuresDisplayDotlessRevision : context.usesCompatibilityStretchContract ? Self.featuresStretchDotlessRevision : context.usesFeatureDotlessContract ? Self.featuresDotlessRevision : context.usesFeatureContract ? Self.featuresRevision : context.usesAuthoringStretchContract ? Self.authoringStretchRevision : context.usesAuthoringContract ? Self.authoringRevision : context.usesTableStretchContract ? Self.tableStretchRevision : context.usesTableContract ? Self.tableRevision : context.usesOperatorDelimiterContract ? Self.operatorDelimiterRevision : context.usesFontStyleContract ? Self.fontStylesRevision : context.usesSymbolContract ? Self.symbolsRevision : (context == .legacy ? Self.revision : Self.greekRevision)
    }
    public let closure: FontClosure
    public let metrics: PreparedKaTeXMetrics
    private let owner: pthread_t
    private var fonts: [FontID: CGFont]
    private var active = false
    private var closed = false

    private struct Inventory: Decodable {
        let schemaVersion: Int
        let revision, commit, profile: String
        let files: [Entry]
        struct Entry: Decodable { let path: String; let bytes: Int; let sha256: String }
    }

    public init(context: KaTeXPreparationContext = .legacy, selection suppliedSelection: FontStyleSelection? = nil,
                operatorSelection: OperatorDelimiterSelection? = nil, tableSelection: TableSelection? = nil,
                authoringSelection: AuthoringSelection? = nil, featureSelection: FeatureSelection? = nil) throws {
        self.context = context
        owner = pthread_self()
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
        let inventoryData = try Data(contentsOf: KaTeXFontAssets.inventoryURL)
        let inventoryHash = "58781d8b4422cc7a63f0abab0f833c67f586aadbd8d9b9d8a15ea98150c416bc"
        guard Self.digest(inventoryData) == inventoryHash else {
            throw ContractError.invalid("KaTeX font inventory hash mismatch")
        }
        let inventory = try JSONDecoder().decode(Inventory.self, from: inventoryData)
        guard inventory.schemaVersion == 1, inventory.revision == KaTeXFontAssets.revision,
              inventory.commit == EngineContract.katexCommit, inventory.profile == LayoutProfile.katex019.rawValue else {
            throw ContractError.invalid("KaTeX font inventory identity mismatch")
        }
        var native: [FontID: CGFont] = [:]
        var resources: [FontResource] = []
        var prepared: [KaTeXFace: [UInt32: PreparedKaTeXGlyph]] = [:]
        for face in faces {
            guard let entry = inventory.files.first(where: { $0.path == "Fonts/" + face.fileName }),
                  let url = KaTeXFontAssets.fontURL(fileName: face.fileName) else {
                throw ContractError.invalid("Missing exact KaTeX face: " + face.rawValue)
            }
            let data = try Data(contentsOf: url)
            guard data.count == entry.bytes, Self.digest(data) == entry.sha256 else {
                throw ContractError.invalid("KaTeX font binary hash/size mismatch")
            }
            let sfnt = try SFNTIdentity(bytes: Array(data))
            guard let provider = CGDataProvider(data: data as CFData), let cg = CGFont(provider),
                  cg.postScriptName as String? == "KaTeX_" + face.rawValue,
                  cg.unitsPerEm == sfnt.unitsPerEm, cg.numberOfGlyphs == sfnt.glyphCount,
                  (cg.variations.map { CFDictionaryGetCount($0) } ?? 0) == 0 else {
                throw ContractError.invalid("KaTeX native face/configuration mismatch")
            }
            let font = try FontResource(id: face.fontID, binarySHA256: SHA256Digest(entry.sha256),
                faceIndex: 0, postScriptName: "KaTeX_" + face.rawValue,
                glyphCount: UInt32(sfnt.glyphCount), unitsPerEm: sfnt.unitsPerEm)
            // Observe native outlines at 1000 drawing points; freeze ink in em units.
            let ct = CTFontCreateWithGraphicsFont(cg, 1000, nil, nil)
            try Self.verify(ct, expected: font, size: 1000)
            var glyphs: [UInt32: PreparedKaTeXGlyph] = [:]
            for scalar in KaTeXMetrics.preparationScalars(face: face, context: context, selection: selection, operatorSelection: operatorSelection) {
                let expectedAdvance = context.usesFontStyleContract
                    ? KaTeXMetrics.physicalAdvance(scalar, face: face)
                    : KaTeXMetrics.character(scalar, face: face)?.advance
                guard scalar <= 0xffff, let expectedAdvance else {
                    throw ContractError.invalid("Unprepared scalar")
                }
                var character = UniChar(scalar), glyph = CGGlyph(0)
                guard CTFontGetGlyphsForCharacters(ct, &character, &glyph, 1), glyph != 0 else {
                    throw ContractError.invalid("Pinned font has missing glyph")
                }
                var advance = CGSize.zero
                CTFontGetAdvancesForGlyphs(ct, .horizontal, &glyph, &advance, 1)
                guard abs(advance.width / 1000 - expectedAdvance) <= (context.usesFontStyleContract ? 0.000001 : 0.0011) else {
                    throw ContractError.invalid("Pinned TeX/native advance mismatch: \(face.rawValue)/\(scalar)")
                }
                let ink = CTFontGetBoundingRectsForGlyphs(ct, .horizontal, &glyph, nil, 1)
                glyphs[scalar] = try .init(glyph: .init(rawValue: glyph), inkX: ink.minX / 1000,
                    inkY: ink.minY / 1000, inkWidth: ink.width / 1000, inkHeight: ink.height / 1000)
            }
            resources.append(font); native[face.fontID] = cg; prepared[face] = glyphs
        }
        closure = try FontClosure(resolution: .katexCompatibility(commit: EngineContract.katexCommit,
            inventorySHA256: SHA256Digest(inventoryHash)), fonts: resources, stage: .observed)
        metrics = try PreparedKaTeXMetrics(closure: closure, glyphs: prepared, context: context, selection: selection, operatorSelection: operatorSelection, tableSelection: tableSelection, authoringSelection: authoringSelection, featureSelection: featureSelection)
        fonts = native
    }

    public func prepare(_ request: ResourcePreparationRequest) throws -> ResourcePreparationOutcome {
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
    public func prepareTextSpace() throws -> PreparedTextSpace {
        guard context == .w24EverydaySource else {
            throw ContractError.invalid("Text space requires the explicit W24 pinned font closure")
        }
        return try measureTextSpace(face: .main)
    }

    /// A separate style selection: each present face receives its own actual
    /// measured blank. Missing physical faces are never replaced by another.
    public func prepareStyledTextSpaces() throws -> PreparedStyledTextSpaces { try prepareStyledTextSpaces(unicodeSelection: false) }

    public func prepareUnicodeTextSpaces() throws -> PreparedStyledTextSpaces { try prepareStyledTextSpaces(unicodeSelection: true) }

    /// Separate v8 request: measure each selected accent in its actual text face.
    public func prepareSharedV8TextSpaces() throws -> PreparedStyledTextSpaces {
        try prepareStyledTextSpaces(unicodeSelection: true, sharedV8Accents: true)
    }

    public func prepareSharedV9TextSpaces() throws -> PreparedStyledTextSpaces {
        try prepareStyledTextSpaces(unicodeSelection: true, sharedV9Accents: true)
    }

    public func prepareSharedV10TextSpaces() throws -> PreparedStyledTextSpaces {
        try prepareStyledTextSpaces(unicodeSelection: true, sharedV9Accents: true)
    }

    public func prepareSharedV11TextSpaces() throws -> PreparedStyledTextSpaces {
        try prepareStyledTextSpaces(unicodeSelection: true, sharedV9Accents: true, sharedV11Dotless: true)
    }

    public func prepareSharedV12TextSpaces() throws -> PreparedStyledTextSpaces {
        try prepareStyledTextSpaces(unicodeSelection: true, sharedV9Accents: true, sharedV11Dotless: true, sharedV12Accents: true)
    }

    public func prepareSharedV15TextSpaces() throws -> PreparedStyledTextSpaces {
        try prepareStyledTextSpaces(unicodeSelection: true, sharedV9Accents: true, sharedV11Dotless: true, sharedV12Accents: true, sharedV15Symbols: true)
    }

    private func prepareStyledTextSpaces(unicodeSelection: Bool, sharedV8Accents: Bool = false, sharedV9Accents: Bool = false, sharedV11Dotless: Bool = false, sharedV12Accents: Bool = false, sharedV15Symbols: Bool = false) throws -> PreparedStyledTextSpaces {
        guard context == .w24EverydaySource else {
            throw ContractError.invalid("Styled text needs the exact W24 font owner")
        }
        let candidates: [KaTeXFace] = [.main, .mainBold, .mainItalic, .mainBoldItalic,
                                       .sansSerif, .sansSerifBold, .sansSerifItalic, .typewriter] + (sharedV15Symbols ? [.ams] : [])
        var spaces: [FontID: PreparedTextSpace] = [:]
        var allGlyphs: [FontID: [UInt32: PreparedStyledTextGlyph]] = [:]
        for face in candidates where closure.fonts.contains(where: { $0.id == face.fontID }) {
            spaces[face.fontID] = try measureTextSpace(face: face)
            var records: [UInt32: PreparedStyledTextGlyph] = [:]
            _ = try withVerifiedFont(face.fontID, pointSize: DrawingPoints(1000)) { font in
                let scalars = Array(UInt32(33)...UInt32(126)) + (unicodeSelection ? [UInt32(0x00a3)] : [])
                    + (sharedV9Accents ? SharedTextUnicodeV9.accentScalars.sorted() : sharedV8Accents ? SharedTextUnicodeV8.accentScalars.sorted() : [])
                    + (sharedV11Dotless ? SharedTextUnicodeV11.dotlessScalars.sorted() : [])
                    + (sharedV12Accents ? SharedTextUnicodeV12.addedAccentScalars.sorted() : [])
                    + (sharedV15Symbols ? SharedTextUnicodeV15.symbolScalars.union(SharedTextUnicodeV15.additionalAccentScalars).subtracting([0x00a3, 0x0131, 0x0237]).sorted() : [])
                for scalar in scalars {
                    // KaTeX's pinned text-mode lookup uses Main-Italic M when
                    // these two Latin glyphs have no direct metrics. The
                    // physical glyph and its advance remain independently
                    // checked against the pinned Main-Italic font.
                    let dotlessAdvance = sharedV11Dotless && face == .mainItalic ? SharedTextUnicodeV11.mainItalicPhysicalAdvance(for: scalar) : nil
                    // The pinned Main-Regular degree glyph has 0.5em physical advance;
                    // KaTeX's separately retained raw metric is 0.75em.
                    let physicalAdvance: Double? = sharedV15Symbols && face == .main && scalar == 0x00b0 ? 0.5 : dotlessAdvance
                    let metricScalar: UInt32 = dotlessAdvance == nil ? scalar : 77
                    guard let raw = KaTeXMetrics.character(metricScalar, face: face) else { continue }
                    var character = UniChar(scalar), glyph = CGGlyph(0)
                    guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1), glyph != 0 else { continue }
                    var advance = CGSize.zero
                    CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &advance, 1)
                    let ink = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &glyph, nil, 1)
                    let observed = Double(advance.width / 1000)
                    guard observed.isFinite, abs((physicalAdvance ?? raw.advance) - observed) <= (physicalAdvance == nil ? 0.0011 : 0.000001),
                          !ink.isNull, !ink.isInfinite else { continue }
                    records[scalar] = try .init(font: face.fontID, scalar: scalar, glyph: .init(rawValue: glyph),
                        advanceEm: observed, inkX: Double(ink.minX / 1000), inkY: Double(ink.minY / 1000),
                        inkWidth: Double(ink.width / 1000), inkHeight: Double(ink.height / 1000), sharedV8Accent: sharedV8Accents, sharedV9Accent: sharedV9Accents, sharedV11Dotless: sharedV11Dotless, sharedV12Accents: sharedV12Accents, sharedV15Symbols: sharedV15Symbols, compatibilityMetricScalar: metricScalar)
                }
            }
            allGlyphs[face.fontID] = records
        }
        return try .init(resources: closure, spaces: spaces, glyphs: allGlyphs, unicodeSelection: unicodeSelection, sharedV8Accents: sharedV8Accents, sharedV9Accents: sharedV9Accents, sharedV11Dotless: sharedV11Dotless, sharedV12Accents: sharedV12Accents)
    }

    private func measureTextSpace(face: KaTeXFace) throws -> PreparedTextSpace {
        var measured: (GlyphID, Double)?
        _ = try withVerifiedFont(face.fontID, pointSize: DrawingPoints(1000)) { font in
            var scalar: UniChar = 0x00a0, glyph = CGGlyph(0)
            guard CTFontGetGlyphsForCharacters(font, &scalar, &glyph, 1), glyph != 0 else {
                throw ContractError.invalid("Pinned text face has no NBSP glyph")
            }
            var advance = CGSize.zero
            CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &advance, 1)
            let ink = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &glyph, nil, 1)
            guard advance.width.isFinite, advance.width > 0, ink.isNull || (ink.width == 0 && ink.height == 0) else {
                throw ContractError.invalid("Pinned NBSP is not a positive-advance blank")
            }
            measured = (.init(rawValue: glyph), Double(advance.width / 1000))
        }
        guard let measured else { throw ContractError.invalid("Text-space measurement did not complete") }
        return try PreparedTextSpace(resources: closure, font: face.fontID, glyph: measured.0, advanceEm: measured.1)
    }

    public func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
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

    public func close() throws {
        try checkContext()
        guard !active else { throw ContractError.invalid("Cannot close during a KaTeX font callback") }
        fonts.removeAll(); closed = true
    }
    private func checkContext() throws {
        guard pthread_equal(owner, pthread_self()) != 0 else {
            throw ContractError.invalid("KaTeX provider used outside its creating thread")
        }
    }
    private static func digest(_ data: Data) -> String {
        Digest.hex(Digest.sha256(data))
    }
    private static func verify(_ font: CTFont, expected: FontResource, size: Double) throws {
        guard CTFontCopyPostScriptName(font) as String == expected.postScriptName,
              CTFontGetGlyphCount(font) == expected.glyphCount, CTFontGetUnitsPerEm(font) == expected.unitsPerEm,
              CTFontGetSize(font) == size,
              (CTFontCopyVariation(font).map { CFDictionaryGetCount($0) } ?? 0) == 0,
              CTFontDescriptorCopyAttribute(CTFontCopyFontDescriptor(font), kCTFontFeatureSettingsAttribute) == nil else {
            throw ContractError.invalid("Actual KaTeX CTFont identity/settings mismatch")
        }
    }
}
