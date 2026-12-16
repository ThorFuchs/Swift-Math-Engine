import SwiftMathModel

/// Explicit compatibility faces, not aliases or a fallback catalogue.
package enum KaTeXFace: String, CaseIterable, Sendable {
    /// A character for a message, as KaTeX's "No character metrics for 'x'".
    package static func quoted(_ scalar: UInt32) -> String {
        let hex = String(scalar, radix: 16, uppercase: true)
        let code = "U+" + String(repeating: "0", count: max(0, 4 - hex.count)) + hex
        guard let character = UnicodeScalar(scalar), !character.properties.isWhitespace else { return code }
        return "'" + String(character) + "' (" + code + ")"
    }
    case main = "Main-Regular", mathItalic = "Math-Italic"
    case size1 = "Size1-Regular", size2 = "Size2-Regular"
    case size3 = "Size3-Regular", size4 = "Size4-Regular"
    case ams = "AMS-Regular", mainItalic = "Main-Italic"
    case mainBold = "Main-Bold", mainBoldItalic = "Main-BoldItalic"
    case mathBoldItalic = "Math-BoldItalic", caligraphic = "Caligraphic-Regular"
    case caligraphicBold = "Caligraphic-Bold", script = "Script-Regular"
    case fraktur = "Fraktur-Regular", frakturBold = "Fraktur-Bold"
    case sansSerif = "SansSerif-Regular", sansSerifBold = "SansSerif-Bold"
    case sansSerifItalic = "SansSerif-Italic", typewriter = "Typewriter-Regular"
    /// The one fixed fallback: STIX Two Math, for the few characters KaTeX
    /// keeps that no KaTeX font draws (see `KaTeXFallback`).
    case stixFallback = "STIXTwoMath-Regular"
    package var fileName: String { self == .stixFallback ? rawValue + ".otf" : "KaTeX_" + rawValue + ".ttf" }
    package var fontID: FontID {
        self == .stixFallback ? .init(rawValue: KaTeXFallback.fontID) : .init(rawValue: "katex-0.19.0/" + rawValue)
    }
    package init(fontFace: KaTeXFontFace) {
        switch fontFace {
        case .mainRegular: self = .main
        case .mainBold: self = .mainBold
        case .mainItalic: self = .mainItalic
        case .mainBoldItalic: self = .mainBoldItalic
        case .mathItalic: self = .mathItalic
        case .mathBoldItalic: self = .mathBoldItalic
        case .amsRegular: self = .ams
        case .caligraphicRegular: self = .caligraphic
        case .caligraphicBold: self = .caligraphicBold
        case .frakturRegular: self = .fraktur
        case .frakturBold: self = .frakturBold
        case .sansRegular: self = .sansSerif
        case .sansBold: self = .sansSerifBold
        case .sansItalic: self = .sansSerifItalic
        case .scriptRegular: self = .script
        case .typewriterRegular: self = .typewriter
        case .size1: self = .size1
        case .size2: self = .size2
        case .size3: self = .size3
        case .size4: self = .size4
        }
    }
    package init(intent: KaTeXAtomFace) {
        switch intent {
        case .mainRegular: self = .main
        case .mathItalic: self = .mathItalic
        case .amsRegular: self = .ams
        case .mainItalic: self = .mainItalic
        }
    }
}

/// Explicit prepared scope. Adding an enum face never expands the legacy closure.
/// The one KaTeX preparation context. The historical W01–W23 contexts were
/// retired with their registries (ADR 0001 step 4); the raw value is kept.
package enum KaTeXPreparationContext: String, Codable, CaseIterable, Hashable, Sendable {
    case w24EverydaySource = "W24.C.katex-everyday.v1"
    package var sourceProfile: SourceProfile { W24Contract.sourceProfile }
    package var layoutProfile: LayoutProfile { .rhoeTeXW24 }
    package var notationSchemaVersion: Int { W24Contract.notationSchemaVersion }
    package func admitsTableEnvironment(_ environment: TableEnvironment) -> Bool {
        if environment.isDisplayEnvironment || TableEnvironment.primary.contains(environment) { return true }
        // Finite activated tier, not implicit admission of future enum cases.
        return [TableEnvironment.matrixStar, .pmatrixStar, .bmatrixStar, .BmatrixStar, .vmatrixStar,
                .VmatrixStar, .subarray, .aligned, .gathered, .alignedat, .tagged, .cd].contains(environment)
    }

    /// Exact independent authority, checked before font loading and again when
    /// freezing portable metrics.
    package func validateAuthoringSelection(_ selection: AuthoringSelection?, registry: RegistryIdentity?) throws {
        guard let selection, selection.tier == .stretch, selection.registry == registry else {
            throw ContractError.invalid("Authoring preparation requires its explicit inherited stretch selection")
        }
    }

    /// Greek tuples are always available; the others need the E contract.
    package func admits(_ tuple: SymbolAtomTuple) -> Bool {
        if tuple.coreText == nil && tuple.compatibilityFace.admits(text: tuple.text, role: tuple.role,
            atomClass: tuple.atomClass, variant: tuple.variant) { return true }
        return SymbolAtomContract.admits(text: tuple.text, role: tuple.role,
            atomClass: tuple.atomClass, variant: tuple.variant, compatibilityFace: tuple.compatibilityFace,
            coreText: tuple.coreText)
    }

    /// Base faces only; selected faces require instance selection.
    package var faces: [KaTeXFace] { [.main, .mathItalic, .size1, .size2, .size3, .size4, .ams, .mainItalic, .stixFallback] }
}

/// The fixed fallback chain of the KaTeX fonts: characters KaTeX keeps but no
/// KaTeX font draws (⊶ ⊷ for \origof and \imageof, Þ þ, ☺ from \char"263a)
/// are drawn from STIX Two Math, pinned to its binary hash. KaTeX leaves them
/// to the browser's fonts; a fixed face makes them render the same everywhere.
/// TeX metrics are the glyph's own advance and ink extent, in em.
package enum KaTeXFallback {
    package static let fontID = "stix-two-math/2.13b171/regular"
    package static let fontSHA256 = OpenTypeMathContract.fontSHA256
    package static let postScriptName = "STIXTwoMath-Regular"
    package static let metrics: [UInt32: KaTeXCharacterMetrics] = [
        0x00de: .init(0, 0.657, 0, 0, 0.572),
        0x00fe: .init(0.22, 0.706, 0, 0, 0.524),
        0x22b6: .init(0, 0.412, 0, 0, 1.172),
        0x22b7: .init(0, 0.412, 0, 0, 1.172),
        0x263a: .init(0.084, 0.745, 0, 0, 1.177),
    ]
    package static var scalars: [UInt32] { metrics.keys.sorted() }
    /// The face that draws `scalar`: the requested KaTeX face, else the fallback.
    package static func face(for scalar: UInt32, requested: KaTeXFace) -> KaTeXFace {
        KaTeXMetrics.character(scalar, face: requested) == nil && metrics[scalar] != nil ? .stixFallback : requested
    }
}

/// TeX em dimensions, deliberately distinct from native ink and drawing points.
package struct KaTeXCharacterMetrics: Hashable, Sendable {
    package let depth, height, italic, skew, advance: Double
    init(_ depth: Double, _ height: Double, _ italic: Double, _ skew: Double, _ advance: Double) {
        self.depth = depth; self.height = height; self.italic = italic
        self.skew = skew; self.advance = advance
    }
}

package enum KaTeXMetrics {
    package static let w24Revision = "W24.C.katex-metrics.everyday.v1"
    package static func character(_ scalar: UInt32, face: KaTeXFace) -> KaTeXCharacterMetrics? {
        if face == .stixFallback { return KaTeXFallback.metrics[scalar] }
        return tables[face]?[scalar] ?? greekTables[face]?[scalar] ?? symbolTables[face]?[scalar] ?? fontStyleTables[face]?[scalar]
    }
    package static func preparationFaces(context: KaTeXPreparationContext, selection: FontStyleSelection? = nil,
                                        operatorSelection: OperatorDelimiterSelection? = nil) -> [KaTeXFace] {
        guard let selection else { return context.faces }
        let used = Set(selection.recipes.filter { $0.nativeGap == nil }.flatMap {
            [KaTeXFace(fontFace: $0.physicalFace), KaTeXFace(fontFace: $0.metricFace)] } +
            (operatorSelection?.glyphRecipes.flatMap { [KaTeXFace(fontFace: $0.physicalFace), KaTeXFace(fontFace: $0.metricFace)] } ?? []))
        let base = context.faces
        return base + KaTeXFace.allCases.filter { used.contains($0) && !base.contains($0) }
    }
    /// Verified physical hmtx plane, independent of TeX lookup/effective width.
    package static func physicalAdvance(_ scalar: UInt32, face: KaTeXFace) -> Double? {
        face == .stixFallback ? KaTeXFallback.metrics[scalar]?.advance : physicalAdvances[face]?[scalar]
    }
    /// Finite policy validation. Callers still require the E-admitted exact recipe.
    /// Raw tables are never edited and a special label cannot exempt arbitrary tuples.
    package static func fontStyleCharacter(_ recipe: FontAtomRecipe) throws -> KaTeXCharacterMetrics {
        guard recipe.nativeGap == nil else { throw ContractError.invalid("Finite font recipe has a native gap") }
        let physical = KaTeXFace(fontFace: recipe.physicalFace)
        let lookup = KaTeXFace(fontFace: recipe.metricFace)
        guard let raw = character(recipe.metricScalar, face: lookup),
              let native = physicalAdvance(recipe.physicalScalar, face: physical) else {
            throw ContractError.invalid("Font recipe lacks exact raw/physical metric plane: " + recipe.id)
        }
        switch recipe.metricPolicy {
        case .strict:
            guard abs(raw.advance - native) <= 0.0011 else {
                throw ContractError.invalid("Strict font recipe advance mismatch: " + recipe.id)
            }
        case .boldFrakturRegularMetrics, .boldFrakturPhysicalAdvance, .boldFrakturPhysicalMetrics:
            guard physical == .frakturBold, lookup == .fraktur,
                  recipe.physicalScalar == recipe.metricScalar,
                  (65...90).contains(recipe.physicalScalar) || (97...122).contains(recipe.physicalScalar) else {
                throw ContractError.invalid("Invalid finite bold Fraktur metric policy")
            }
            if recipe.metricPolicy != .boldFrakturRegularMetrics {
                let height = recipe.metricPolicy == .boldFrakturPhysicalMetrics
                    ? (boldFrakturHeights[recipe.physicalScalar] ?? raw.height) : raw.height
                return .init(raw.depth, height, raw.italic, raw.skew, native)
            }
        case .wideBoldItalicPhysicalMetrics:
            guard recipe.sourceKind == .wideLiteral, physical == .mathBoldItalic, lookup == .mainBoldItalic,
                  recipe.physicalScalar == recipe.metricScalar,
                  (65...90).contains(recipe.physicalScalar) || (97...122).contains(recipe.physicalScalar),
                  let effective = character(recipe.physicalScalar, face: physical),
                  abs(effective.advance - native) <= 0.0011 else {
                throw ContractError.invalid("Invalid finite wide bold italic metric policy")
            }
            return effective
        case .degreeLogicalAdvance:
            guard recipe.physicalScalar == 176, recipe.metricScalar == 176, physical == lookup,
                  [.main, .mainBold, .mainItalic, .mainBoldItalic, .sansSerif, .sansSerifBold, .sansSerifItalic].contains(physical) else {
                throw ContractError.invalid("Invalid finite degree logical/physical policy")
            }
            // KaTeX's table gives the degree sign a wider advance than its
            // glyph; the browser sets the glyph's own, and so do we.
            return .init(raw.depth, raw.height, raw.italic, raw.skew, native)
        }
        return raw
    }
    /// Closed E-owned recipe plus finite tuple checks. No raw metric mutations.
    package static func operatorCharacter(_ recipe: OperatorGlyphRecipe) throws -> KaTeXCharacterMetrics {
        guard OperatorDelimiterContract.glyphRecipe(id: recipe.id) == recipe,
              let raw = character(recipe.metricScalar, face: KaTeXFace(fontFace: recipe.metricFace)),
              let physical = physicalAdvance(recipe.physicalScalar, face: KaTeXFace(fontFace: recipe.physicalFace)) else {
            throw ContractError.invalid("Unknown operator glyph or missing physical/lookup metric plane")
        }
        switch recipe.metricPolicy {
        case .strict:
            guard abs(raw.advance - physical) <= 0.0011 else { throw ContractError.invalid("Strict operator glyph advance mismatch") }
            return raw
        case .multipleIntegralPhysicalAdvance:
            guard [.size1, .size2].contains(recipe.physicalFace), recipe.physicalFace == recipe.metricFace,
                  recipe.physicalScalar == recipe.metricScalar, [0x222c, 0x222d].contains(recipe.physicalScalar) else {
                throw ContractError.invalid("Invalid finite multiple-integral metric policy")
            }
            return .init(raw.depth, raw.height, raw.italic, raw.skew, physical)
        case .operatorNameSubstitution:
            guard recipe.physicalFace == .mainRegular, recipe.metricFace == .mainRegular,
                  (recipe.physicalScalar == 45 && recipe.metricScalar == 0x2212) ||
                  (recipe.physicalScalar == 42 && recipe.metricScalar == 0x2217),
                  let effective = character(recipe.physicalScalar, face: .main), abs(effective.advance - physical) <= 0.0011 else {
                throw ContractError.invalid("Invalid finite operator-name substitution")
            }
            return effective
        }
    }
    /// The finite base set: ASCII and Greek atoms of the base faces, the sum
    /// operator and the admitted symbol tuples. The pinned Main-Regular degree
    /// stays out: its raw TeX advance 0.75em differs from the native hmtx 0.5em.
    private static func baseScalars(face: KaTeXFace) -> [UInt32] {
        guard KaTeXPreparationContext.w24EverydaySource.faces.contains(face), let table = tables[face] ?? greekTables[face] else { return [] }
        let historical = table.keys.filter { (33...126).contains($0) || $0 == 0x2211 }
        let intent: KaTeXAtomFace
        switch face {
        case .main: intent = .mainRegular
        case .mathItalic: intent = .mathItalic
        case .ams: intent = .amsRegular
        case .mainItalic: intent = .mainItalic
        default: return historical.sorted()
        }
        let variant: MathVariant = intent == .mathItalic || intent == .mainItalic ? .italic : .normal
        let explicit = table.keys.filter {
            guard let scalar = UnicodeScalar($0) else { return false }
            return intent.admits(text: String(scalar), role: .identifier, atomClass: .ordinary, variant: variant)
        }
        let symbols = SymbolAtomContract.additionalTuples.filter {
            $0.compatibilityFace == intent && KaTeXPreparationContext.w24EverydaySource.admits($0)
        }.compactMap { tuple -> UInt32? in
            guard tuple.text.unicodeScalars.count == 1 else { return nil }
            return tuple.text.unicodeScalars.first?.value
        }
        return Set(historical + explicit + symbols).filter { !(face == .main && $0 == 0x00b0) }.sorted()
    }
    package static func preparationScalars(face: KaTeXFace, context: KaTeXPreparationContext,
        selection: FontStyleSelection? = nil, operatorSelection: OperatorDelimiterSelection? = nil) -> [UInt32] {
        guard let selection else { return [] }
        if face == .stixFallback { return KaTeXFallback.scalars }
        let explicit = selection.recipes.filter { $0.nativeGap == nil && KaTeXFace(fontFace: $0.physicalFace) == face }.map(\.physicalScalar)
        let operators = operatorSelection?.glyphRecipes.filter { KaTeXFace(fontFace: $0.physicalFace) == face }.map(\.physicalScalar) ?? []
        // The pinned Main slash for negated relations. Geometry and logical
        // zero advance remain C-owned; raw metrics are unchanged.
        let relation: [UInt32] = [.main, .mainBold].contains(face) ? [0xE020] : []
        // KaTeX symbols its fonts lack (\origof, \imageof) have no metrics
        // and stay unprepared, so only their use fails.
        return Array(Set(baseScalars(face: face) + explicit + operators + KaTeXFeatureMetrics.scalars(face: face) + relation))
            .filter { physicalAdvance($0, face: face) != nil }.sorted()
    }
}

/// Port of the used sigmas/xis in pinned src/fontMetrics.ts. Index: text, script, scriptscript.
package struct KaTeXParameters: Sendable {
    private let index: Int
    package init(style: MathStyle) { index = style == .script ? 1 : (style == .scriptScript ? 2 : 0) }
    package let xHeight = 0.431
    package let axis = 0.25
    // Table/absolute-unit metrics are invariant across the three size indexes.
    // They are distinct from the script fraction/default rule thickness below.
    package let ptPerEm = 10.0
    package let arrayRuleWidth = 0.04
    package let doubleRuleSep = 0.2
    package var quad: Double { [1.0, 1.171, 1.472][index] }
    package var rule: Double { [0.04, 0.049, 0.049][index] }
    package var num1: Double { [0.677, 0.732, 0.925][index] }
    package var num2: Double { [0.394, 0.384, 0.387][index] }
    package var num3: Double { [0.444, 0.471, 0.504][index] }
    package var denom1: Double { [0.686, 0.752, 1.025][index] }
    package var denom2: Double { [0.345, 0.344, 0.532][index] }
    package var sup1: Double { [0.413, 0.503, 0.504][index] }
    package var sup2: Double { [0.363, 0.431, 0.404][index] }
    package var sup3: Double { [0.289, 0.286, 0.294][index] }
    package var sub1: Double { [0.150, 0.143, 0.200][index] }
    package var sub2: Double { [0.247, 0.286, 0.400][index] }
    package var supDrop: Double { [0.386, 0.353, 0.494][index] }
    package var subDrop: Double { [0.050, 0.071, 0.100][index] }
    package var bigOp5: Double { [0.1, 0.143, 0.143][index] }
    package var bigOp4: Double { [0.6, 0.611, 0.611][index] }
}

/// Immutable native observations at one em. No Apple objects cross this boundary.
package struct PreparedKaTeXGlyph: Hashable, Sendable {
    package let glyph: GlyphID
    package let inkX, inkY, inkWidth, inkHeight: Double
    package init(glyph: GlyphID, inkX: Double, inkY: Double, inkWidth: Double, inkHeight: Double) throws {
        guard glyph.rawValue != 0, [inkX, inkY, inkWidth, inkHeight].allSatisfy(\.isFinite),
              inkWidth >= 0, inkHeight >= 0 else { throw ContractError.invalid("Invalid prepared glyph") }
        self.glyph = glyph; self.inkX = inkX; self.inkY = inkY
        self.inkWidth = inkWidth; self.inkHeight = inkHeight
    }
}

package struct PreparedKaTeXMetrics: Sendable {
    private struct OperatorKey: Hashable, Sendable { let face: KaTeXFontFace; let scalar: UInt32 }
    package let closure: FontClosure
    package let context: KaTeXPreparationContext
    package let selection: FontStyleSelection?
    package let operatorSelection: OperatorDelimiterSelection?
    package let tableSelection: TableSelection?
    package let authoringSelection: AuthoringSelection?
    package let featureSelection: FeatureSelection?
    package var faces: [KaTeXFace] { KaTeXMetrics.preparationFaces(context: context, selection: selection, operatorSelection: operatorSelection) }
    package func preparationScalars(face: KaTeXFace) -> [UInt32] {
        KaTeXMetrics.preparationScalars(face: face, context: context, selection: selection, operatorSelection: operatorSelection)
    }
    package var producerRevision: String { KaTeXMetrics.w24Revision }
    private let glyphs: [KaTeXFace: [UInt32: PreparedKaTeXGlyph]]
    // Immutable bounded indexes over exactly the selected E-owned records.
    // They retain portable values only, never notation, layout results or Apple handles.
    private let operatorByID: [String: OperatorGlyphRecipe]
    private let operatorByPhysical: [OperatorKey: OperatorGlyphRecipe]
    private let operatorMetrics: [String: KaTeXCharacterMetrics]
    package init(closure: FontClosure, glyphs: [KaTeXFace: [UInt32: PreparedKaTeXGlyph]],
                context: KaTeXPreparationContext, selection: FontStyleSelection? = nil,
                operatorSelection: OperatorDelimiterSelection? = nil, tableSelection: TableSelection? = nil,
                authoringSelection: AuthoringSelection? = nil, featureSelection: FeatureSelection? = nil) throws {
        guard selection != nil else {
            throw ContractError.invalid("Font metrics require their exact explicit selection")
        }
        guard operatorSelection != nil, operatorSelection?.fontStyle == selection else {
            throw ContractError.invalid("Prepared operator metrics require exact matching explicit selection")
        }
        guard let tableSelection, tableSelection.registry == operatorSelection?.registry,
              tableSelection.environments.allSatisfy({ context.admitsTableEnvironment($0) }) else {
            throw ContractError.invalid("Prepared table metrics require their matching finite selection")
        }
        try context.validateFeatureSelection(featureSelection, registry: tableSelection.registry)
        try context.validateAuthoringSelection(authoringSelection, registry: tableSelection.registry)
        let faces = KaTeXMetrics.preparationFaces(context: context, selection: selection, operatorSelection: operatorSelection)
        guard case .katexCompatibility(let commit, let inventory) = closure.resolution,
              commit == EngineContract.katexCommit,
              inventory.hex == "58781d8b4422cc7a63f0abab0f833c67f586aadbd8d9b9d8a15ea98150c416bc",
              Set(closure.fonts.map(\.id)) == Set(faces.map(\.fontID)),
              Set(glyphs.keys) == Set(faces) else {
            throw ContractError.invalid("Prepared metrics require the exact compatibility closure")
        }
        for face in faces {
            guard let font = closure.fonts.first(where: { $0.id == face.fontID }),
                  let entries = glyphs[face],
                  Set(entries.keys) == Set(KaTeXMetrics.preparationScalars(face: face, context: context, selection: selection, operatorSelection: operatorSelection)),
                  entries.values.allSatisfy({ UInt32($0.glyph.rawValue) < font.glyphCount }) else {
                throw ContractError.invalid("Incomplete or out-of-range prepared glyph map")
            }
        }
        self.closure = closure; self.glyphs = glyphs; self.context = context; self.selection = selection
        self.operatorSelection = operatorSelection
        self.tableSelection = tableSelection
        self.authoringSelection = authoringSelection
        self.featureSelection = featureSelection
        var byID: [String: OperatorGlyphRecipe] = [:]
        var physical: [OperatorKey: OperatorGlyphRecipe] = [:]
        var dimensions: [String: KaTeXCharacterMetrics] = [:]
        for recipe in operatorSelection?.glyphRecipes ?? [] {
            guard byID.updateValue(recipe, forKey: recipe.id) == nil else { throw ContractError.invalid("Duplicate prepared operator recipe") }
            dimensions[recipe.id] = try KaTeXMetrics.operatorCharacter(recipe)
            if recipe.nameKey == nil && recipe.physicalFace == recipe.metricFace && recipe.physicalScalar == recipe.metricScalar {
                let key = OperatorKey(face: recipe.physicalFace, scalar: recipe.physicalScalar)
                guard physical.updateValue(recipe, forKey: key) == nil else { throw ContractError.invalid("Ambiguous prepared physical operator tuple") }
            }
        }
        operatorByID = byID; operatorByPhysical = physical; operatorMetrics = dimensions
    }
    package func glyph(_ scalar: UInt32, face: KaTeXFace) -> PreparedKaTeXGlyph? { glyphs[face]?[scalar] }
    package func operatorGlyphRecipe(id: String) -> OperatorGlyphRecipe? { operatorByID[id] }
    package func operatorGlyphRecipe(face: KaTeXFontFace, scalar: UInt32) -> OperatorGlyphRecipe? {
        operatorByPhysical[.init(face: face, scalar: scalar)]
    }
    package func operatorCharacter(recipeID: String) -> KaTeXCharacterMetrics? { operatorMetrics[recipeID] }
}
