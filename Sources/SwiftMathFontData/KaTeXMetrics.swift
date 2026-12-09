import SwiftMathModel

/// Explicit compatibility faces, not aliases or a fallback catalogue.
package enum KaTeXFace: String, CaseIterable, Sendable {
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
    package var fileName: String { "KaTeX_" + rawValue + ".ttf" }
    package var fontID: FontID { .init(rawValue: "katex-0.19.0/" + rawValue) }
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
package enum KaTeXPreparationContext: String, Codable, CaseIterable, Hashable, Sendable {
    case legacy = "W01.C.legacy.v1"
    case greek95 = "W07.C.greek95.v1"
    case greek98 = "W07.C.greek98.v1"
    case greek123 = "W07.C.greek123.v1"
    case symbolsMain = "W08.C.symbolsMain.v1"
    case symbolsAMS = "W08.C.symbolsAMS.v1"
    case symbolsAll = "W08.C.symbolsAll.v1"

    case fontStyles = "W09.C.fontStyles.v1"
    case operatorsAndDelimiters = "W10.C.operatorsAndDelimiters.v1"
    case operatorsAndDelimitersV2 = "W10.C.operatorsAndDelimiters.v2"
    case operatorsAndDelimitersV3 = "W12.C.operatorsAndDelimiters.v3"
    case tablesPrimary = "W13.C.tables-primary.v1"
    case tablesStretch = "W13.C.tables-stretch.v1"
    case authoringPrimary = "W14.C.authoring-primary.v1"
    case authoringStretch = "W14.C.authoring-stretch.v1"
    case featuresPrimary = "W16.C.features-primary.v1"
    case featuresPrimaryDotless = "W16.C.features-primary-dotless.v1"
    case featuresStretchDotless = "W18.C.features-stretch-dotless.v1"
    case featuresDisplayDotless = "W18.C.features-display-dotless.v1"
    case featuresStretchDotlessV2 = "W18.C.features-stretch-dotless.v2"
    case featuresDisplayDotlessV2 = "W18.C.features-display-dotless.v2"
    case featuresConvergenceDotless = "W19.E.features-convergence-dotless.v1"
    /// Same finite source/resources as convergence; explicit repaired layout policy.
    case featuresEmptyFractions = "W20.E.features-empty-fractions.v1"
    /// Explicit new source binding with the frozen physical KaTeX inventory.
    case w23CommonSource = "W23.C.katex-common.v1"
    case w23RawDataLiteral = "W23.C.katex-raw-data-literal.v1"
    case w24EverydaySource = "W24.C.katex-everyday.v1"
    package var usesEmptyFractionPolicy: Bool { self == .featuresEmptyFractions || self == .w23CommonSource || self == .w23RawDataLiteral || self == .w24EverydaySource }
    package var sourceProfile: SourceProfile { self == .w24EverydaySource ? W24Contract.sourceProfile : self == .w23RawDataLiteral ? RawDataContract.sourceProfile : self == .w23CommonSource ? W23Contract.sourceProfile : .katex019 }
    package var usesCompatibilityRegistrationContract: Bool { self == .featuresStretchDotlessV2 || self == .featuresDisplayDotlessV2 || self == .featuresConvergenceDotless || self == .featuresEmptyFractions || self == .w23CommonSource || self == .w23RawDataLiteral || self == .w24EverydaySource }
    package var usesCompatibilityDisplayContract: Bool { self == .featuresDisplayDotless || self == .featuresDisplayDotlessV2 || self == .featuresConvergenceDotless || self == .featuresEmptyFractions || self == .w23CommonSource || self == .w23RawDataLiteral || self == .w24EverydaySource }
    package var usesCompatibilityStretchContract: Bool { self == .featuresStretchDotless || self == .featuresStretchDotlessV2 || usesCompatibilityDisplayContract }
    package var usesFeatureDotlessContract: Bool { self == .featuresPrimaryDotless || usesCompatibilityStretchContract }
    package var usesFeatureContract: Bool { self == .featuresPrimary || usesFeatureDotlessContract }
    package var usesAuthoringStretchContract: Bool { self == .authoringStretch || usesFeatureContract }
    package var usesAuthoringContract: Bool { self == .authoringPrimary || usesAuthoringStretchContract }
    package var usesTableStretchContract: Bool { self == .tablesStretch }
    package var usesTableContract: Bool { self == .tablesPrimary || usesTableStretchContract || usesAuthoringContract }
    package func admitsTableEnvironment(_ environment: TableEnvironment) -> Bool {
        guard usesTableContract else { return false }
        if environment.isDisplayEnvironment { return usesCompatibilityDisplayContract }
        if TableEnvironment.primary.contains(environment) { return true }
        guard usesTableStretchContract || usesAuthoringContract else { return false }
        // Finite activated W13 tier, not implicit admission of future enum cases.
        return [TableEnvironment.matrixStar, .pmatrixStar, .bmatrixStar, .BmatrixStar, .vmatrixStar,
                .VmatrixStar, .subarray, .aligned, .gathered, .alignedat].contains(environment)
    }
    package var usesClasslessMiddlePolicy: Bool { self == .operatorsAndDelimitersV3 || usesTableContract }
    package var usesScopedBuiltinNameCorrection: Bool { self == .operatorsAndDelimitersV2 || usesClasslessMiddlePolicy }
    package var usesOperatorDelimiterContract: Bool { self == .operatorsAndDelimiters || usesScopedBuiltinNameCorrection }
    package var usesFontStyleContract: Bool { self == .fontStyles || usesOperatorDelimiterContract }
    package var notationSchemaVersion: Int {
        if self == .w24EverydaySource { return W24Contract.notationSchemaVersion }
        if usesFeatureContract { return FeatureContract.schemaVersion }
        if usesAuthoringContract { return AuthoringContract.schemaVersion }
        if usesTableContract { return TableContract.schemaVersion }
        if usesOperatorDelimiterContract { return OperatorDelimiterContract.schemaVersion }
        return usesFontStyleContract ? FontStyleContract.schemaVersion : (usesSymbolContract ? SymbolAtomContract.schemaVersion : (self == .legacy ? 1 : 2))
    }
    package var usesSymbolContract: Bool {
        switch self {
        case .symbolsMain, .symbolsAMS, .symbolsAll, .fontStyles, .operatorsAndDelimiters, .operatorsAndDelimitersV2, .operatorsAndDelimitersV3, .tablesPrimary, .tablesStretch, .authoringPrimary, .authoringStretch, .featuresPrimary, .featuresPrimaryDotless, .featuresStretchDotless, .featuresDisplayDotless, .featuresStretchDotlessV2, .featuresDisplayDotlessV2, .featuresConvergenceDotless, .featuresEmptyFractions, .w23CommonSource, .w23RawDataLiteral, .w24EverydaySource: true
        default: false
        }
    }
    package var layoutProfile: LayoutProfile { self == .w24EverydaySource ? .rhoeTeXW24 : self == .w23RawDataLiteral ? .rhoeTeXW23RawDataLiteralV1 : self == .w23CommonSource ? .rhoeTeXW23 : self == .featuresEmptyFractions ? .rhoeTeXFeaturesV7 : self == .featuresConvergenceDotless ? .rhoeTeXFeaturesV6 : self == .featuresDisplayDotlessV2 ? .rhoeTeXFeaturesV5 : self == .featuresStretchDotlessV2 ? .rhoeTeXFeaturesV4 : usesCompatibilityDisplayContract ? .rhoeTeXFeaturesV3 : usesCompatibilityStretchContract ? .rhoeTeXFeaturesV2 : usesFeatureContract ? .rhoeTeXFeaturesV1 : usesAuthoringStretchContract ? .rhoeTeXAuthoringV2 : usesAuthoringContract ? .rhoeTeXAuthoringV1 : usesTableStretchContract ? .rhoeTeXTableV2 : usesTableContract ? .rhoeTeXTableV1 : usesClasslessMiddlePolicy ? .rhoeTeXOperatorDelimiterV3 : usesScopedBuiltinNameCorrection ? .rhoeTeXOperatorDelimiterV2 : (usesOperatorDelimiterContract ? .rhoeTeXOperatorDelimiterV1 : (usesFontStyleContract ? .rhoeTeXFontStyleV1 : (usesSymbolContract ? .rhoeTeXQualityV1 : .katex019))) }

    /// Exact independent authority, checked before font loading and again when
    /// freezing portable metrics. Old contexts prohibit the new selection.
    package func validateAuthoringSelection(_ selection: AuthoringSelection?, registry: RegistryIdentity?) throws {
        guard usesAuthoringContract == (selection != nil) else {
            throw ContractError.invalid("Authoring preparation requires its explicit selection; old contexts prohibit it")
        }
        if let selection {
            if usesFeatureContract {
                guard selection.tier == .stretch, selection.registry == registry else {
                    throw ContractError.invalid("Feature inherited authoring selection mismatch")
                }
                return
            }
            let tier: AuthoringTier = usesAuthoringStretchContract ? .stretch : .primary
            let revision = usesAuthoringStretchContract ? "E14.authoring-stretch.v1" : "E14.authoring-primary.v1"
            let digest = usesAuthoringStretchContract
                ? "327393461765387aba5b49499b5b38b8c6a6a3caf91cf2cf4a1953bbd2e39231"
                : "4d2fc525df96125b79a0e26985c965deeea4cb79dee7aefa17e2137551eb7fcb"
            guard selection.tier == tier, selection.registry == registry,
                  selection.registry.revision == revision, selection.registry.digest.hex == digest else {
                throw ContractError.invalid("Authoring preparation requires the exact released registry/tier")
            }
        }
    }

    /// Preparation stage is independent of registry spelling/dispatch. Greek tuples
    /// remain available in each additive stage; new tuples require the E contract.
    package func admits(_ tuple: SymbolAtomTuple) -> Bool {
        guard usesSymbolContract else { return false }
        if tuple.coreText == nil && tuple.compatibilityFace.admits(text: tuple.text, role: tuple.role,
            atomClass: tuple.atomClass, variant: tuple.variant) { return true }
        guard SymbolAtomContract.admits(text: tuple.text, role: tuple.role,
            atomClass: tuple.atomClass, variant: tuple.variant, compatibilityFace: tuple.compatibilityFace,
            coreText: tuple.coreText) else { return false }
        switch self {
        case .symbolsMain: return tuple.compatibilityFace == .mainRegular && [.binary, .relation, .punctuation].contains(tuple.atomClass)
        case .symbolsAMS: return [.mainRegular, .amsRegular].contains(tuple.compatibilityFace)
            && [.binary, .relation, .punctuation].contains(tuple.atomClass)
        case .symbolsAll, .fontStyles, .operatorsAndDelimiters, .operatorsAndDelimitersV2, .operatorsAndDelimitersV3, .tablesPrimary, .tablesStretch, .authoringPrimary, .authoringStretch, .featuresPrimary, .featuresPrimaryDotless, .featuresStretchDotless, .featuresDisplayDotless, .featuresStretchDotlessV2, .featuresDisplayDotlessV2, .featuresConvergenceDotless, .featuresEmptyFractions, .w23CommonSource, .w23RawDataLiteral, .w24EverydaySource: return true
        default: return false
        }
    }

    package var faces: [KaTeXFace] {
        let historical: [KaTeXFace] = [.main, .mathItalic, .size1, .size2, .size3, .size4]
        switch self {
        case .legacy, .greek95: return historical
        case .greek98: return historical + [.ams]
        case .greek123, .symbolsMain, .symbolsAMS, .symbolsAll: return historical + [.ams, .mainItalic]
        case .fontStyles, .operatorsAndDelimiters, .operatorsAndDelimitersV2, .operatorsAndDelimitersV3, .tablesPrimary, .tablesStretch, .authoringPrimary, .authoringStretch, .featuresPrimary, .featuresPrimaryDotless, .featuresStretchDotless, .featuresDisplayDotless, .featuresStretchDotlessV2, .featuresDisplayDotlessV2, .featuresConvergenceDotless, .featuresEmptyFractions, .w23CommonSource, .w23RawDataLiteral, .w24EverydaySource: return historical + [.ams, .mainItalic] // Base only; selected faces require instance selection.
        }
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
    package static let revision = "W01.C.katex-metrics.v1"
    package static let w24Revision = "W24.C.katex-metrics.everyday.v1"
    package static let w23Revision = "W23.C.katex-metrics.common.v1"
    package static let w23RawDataRevision = "W23.C.katex-metrics.raw-data-literal.v1"
    package static let greekRevision = "W07.C.katex-metrics.v2"
    package static let symbolsRevision = "W08.C.katex-metrics.v3"
    package static let fontStylesRevision = "W09.C.katex-metrics.v4"
    package static let operatorDelimiterRevision = "W10.C.katex-metrics.v5"
    package static let tableRevision = "W13.C.katex-metrics.tables.v1"
    package static let tableStretchRevision = "W13.C.katex-metrics.tables.v2"
    package static let authoringRevision = "W14.C.katex-metrics.authoring.v1"
    package static let authoringStretchRevision = "W14.C.katex-metrics.authoring-stretch.v1"
    package static let featuresRevision = "W16.C.katex-metrics.features.v1"
    package static let featuresDotlessRevision = "W16.C.katex-metrics.features-dotless.v1"
    package static let featuresStretchDotlessRevision = "W18.C.katex-metrics.features-stretch-dotless.v1"
    package static let featuresStretchDotlessV2Revision = "W18.C.katex-metrics.features-stretch-dotless.v2"
    package static let featuresDisplayDotlessRevision = "W18.C.katex-metrics.features-display-dotless.v1"
    package static let featuresDisplayDotlessV2Revision = "W18.C.katex-metrics.features-display-dotless.v2"
    /// Explicit unresolved pinned-data mismatch, not fallback or a relaxed
    /// hmtx guard. The other finite tuples can prepare; this exact glyph cannot.
    package static func preparationGap(scalar: UInt32, face: KaTeXFace, context: KaTeXPreparationContext) -> String? {
        if context == .symbolsAll && face == .main && scalar == 0x00b0 {
            return "Unresolved pinned degree: raw TeX advance 0.75em differs from exact Main-Regular native hmtx 0.5em"
        }
        return nil
    }
    package static func character(_ scalar: UInt32, face: KaTeXFace) -> KaTeXCharacterMetrics? {
        tables[face]?[scalar] ?? greekTables[face]?[scalar] ?? symbolTables[face]?[scalar] ?? fontStyleTables[face]?[scalar]
    }
    package static func preparationFaces(context: KaTeXPreparationContext, selection: FontStyleSelection? = nil,
                                        operatorSelection: OperatorDelimiterSelection? = nil) -> [KaTeXFace] {
        guard context.usesFontStyleContract, let selection else { return context.faces }
        let used = Set(selection.recipes.filter { $0.nativeGap == nil }.flatMap {
            [KaTeXFace(fontFace: $0.physicalFace), KaTeXFace(fontFace: $0.metricFace)] } +
            (operatorSelection?.glyphRecipes.flatMap { [KaTeXFace(fontFace: $0.physicalFace), KaTeXFace(fontFace: $0.metricFace)] } ?? []))
        let base = context.faces
        return base + KaTeXFace.allCases.filter { used.contains($0) && !base.contains($0) }
    }
    /// Verified physical hmtx plane, independent of TeX lookup/effective width.
    package static func physicalAdvance(_ scalar: UInt32, face: KaTeXFace) -> Double? {
        physicalAdvances[face]?[scalar]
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
    /// A bounded first slice: ASCII mathematical atoms and the sum operator.
    /// Text shaping, Unicode alias resolution and fallback belong to other stages.
    package static func preparationScalars(face: KaTeXFace, context: KaTeXPreparationContext = .legacy,
        selection: FontStyleSelection? = nil, operatorSelection: OperatorDelimiterSelection? = nil) -> [UInt32] {
        if context.usesFontStyleContract {
            guard let selection else { return [] }
            let old = preparationScalars(face: face, context: .symbolsAll)
            let explicit = selection.recipes.filter { $0.nativeGap == nil && KaTeXFace(fontFace: $0.physicalFace) == face }.map(\.physicalScalar)
            let operators = operatorSelection?.glyphRecipes.filter { KaTeXFace(fontFace: $0.physicalFace) == face }.map(\.physicalScalar) ?? []
            let accents = context.usesFeatureContract ? KaTeXFeatureMetrics.scalars(face: face) : []
            // Only this explicit new source context prepares the pinned Main slash.
            // Geometry and logical zero advance remain C-owned; raw metrics are unchanged.
            let relation: [UInt32] = context == .w24EverydaySource && [.main,.mainBold].contains(face) ? [0xE020] : []
            return Array(Set(old + explicit + operators + accents + relation)).sorted()
        }
        guard context.faces.contains(face), let table = tables[face] ?? greekTables[face] else { return [] }
        let historical = table.keys.filter { (33...126).contains($0) || $0 == 0x2211 }
        guard context != .legacy else { return historical.sorted() }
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
        let symbols = context.usesSymbolContract ? SymbolAtomContract.additionalTuples.filter {
            $0.compatibilityFace == intent && context.admits($0)
        }.compactMap { tuple -> UInt32? in
            guard tuple.text.unicodeScalars.count == 1 else { return nil }
            return tuple.text.unicodeScalars.first?.value
        } : []
        return Set(historical + explicit + symbols).filter {
            preparationGap(scalar: $0, face: face, context: context) == nil
        }.sorted()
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
    package var producerRevision: String {
        context == .w24EverydaySource ? KaTeXMetrics.w24Revision : context == .w23RawDataLiteral ? KaTeXMetrics.w23RawDataRevision : context == .w23CommonSource ? KaTeXMetrics.w23Revision : (context == .featuresConvergenceDotless || context == .featuresEmptyFractions) ? "W19.E.katex-metrics.convergence.v1" : context == .featuresDisplayDotlessV2 ? KaTeXMetrics.featuresDisplayDotlessV2Revision : context == .featuresStretchDotlessV2 ? KaTeXMetrics.featuresStretchDotlessV2Revision : context.usesCompatibilityDisplayContract ? KaTeXMetrics.featuresDisplayDotlessRevision : context.usesCompatibilityStretchContract ? KaTeXMetrics.featuresStretchDotlessRevision : context.usesFeatureDotlessContract ? KaTeXMetrics.featuresDotlessRevision : context.usesFeatureContract ? KaTeXMetrics.featuresRevision : context.usesAuthoringStretchContract ? KaTeXMetrics.authoringStretchRevision : context.usesAuthoringContract ? KaTeXMetrics.authoringRevision : context.usesTableStretchContract ? KaTeXMetrics.tableStretchRevision : context.usesTableContract ? KaTeXMetrics.tableRevision : context.usesOperatorDelimiterContract ? KaTeXMetrics.operatorDelimiterRevision : context.usesFontStyleContract ? KaTeXMetrics.fontStylesRevision : context.usesSymbolContract ? KaTeXMetrics.symbolsRevision :
            (context == .legacy ? KaTeXMetrics.revision : KaTeXMetrics.greekRevision)
    }
    private let glyphs: [KaTeXFace: [UInt32: PreparedKaTeXGlyph]]
    // Immutable bounded indexes over exactly the selected E-owned records.
    // They retain portable values only, never notation, layout results or Apple handles.
    private let operatorByID: [String: OperatorGlyphRecipe]
    private let operatorByPhysical: [OperatorKey: OperatorGlyphRecipe]
    private let operatorMetrics: [String: KaTeXCharacterMetrics]
    package init(closure: FontClosure, glyphs: [KaTeXFace: [UInt32: PreparedKaTeXGlyph]],
                context: KaTeXPreparationContext = .legacy, selection: FontStyleSelection? = nil,
                operatorSelection: OperatorDelimiterSelection? = nil, tableSelection: TableSelection? = nil,
                authoringSelection: AuthoringSelection? = nil, featureSelection: FeatureSelection? = nil) throws {
        guard context.usesFontStyleContract == (selection != nil) else {
            throw ContractError.invalid("Font metrics require exact explicit selection; old contexts prohibit it")
        }
        guard context.usesOperatorDelimiterContract == (operatorSelection != nil),
              operatorSelection == nil || operatorSelection?.fontStyle == selection else {
            throw ContractError.invalid("Prepared operator metrics require exact matching explicit selection")
        }
        guard context.usesTableContract == (tableSelection != nil),
              tableSelection == nil || (tableSelection?.registry == operatorSelection?.registry &&
                tableSelection?.environments.allSatisfy({ context.admitsTableEnvironment($0) }) == true) else {
            throw ContractError.invalid("Prepared table metrics require their matching finite selection")
        }
        try context.validateFeatureSelection(featureSelection, registry: tableSelection?.registry)
        try context.validateAuthoringSelection(authoringSelection, registry: tableSelection?.registry)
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
