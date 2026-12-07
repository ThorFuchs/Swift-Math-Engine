import Foundation
import RhoeMathModel
import RhoeMathCatalog

/// Explicit output policy; legacy defaults and historical XML stay reproducible.
public enum CoreMiddleSpacing: String, Codable, Hashable, Sendable {
    case legacyRelations
    case classlessMiddle
}

/// Explicit opt-in recipe. Released selectors and defaults stay reproducible.
public enum CorePresentationPolicy: String, Codable, Hashable, Sendable {
    case released
    case structuralW25
    case structuralW26
    /// Separate authenticated text style policy; historical W26 output is frozen.
    case textStylesV2
    /// A finite, CSS-free Core projection of the exact W24 compilation.
    case coreW24
    /// Standalone successor with bounded inline styles for authenticated current notation.
    case core2025V2
}

/// Direct logical MathML recipes, independent of native layout. Historical Core
/// policies stay frozen; explicit W23 Presentation output requires its exact CSS.
/// No exact-font or browser-rendering fidelity is implied by structural export.
public struct CoreExporter: CoreExporting, TextCoreExporting {
    /// Legacy exports stay reproducible; extended contexts name the new recipe.
    public static let revision = "W01.B.Core.direct.v1"
    public static let greekRevision = "W07.B.Core.greek.v1"
    public static let symbolsRevision = "W08.B.Core.symbols.v2"
    public static let fontStyleRevision = "W09.B.Core.fontstyle.v2"
    public static let operatorDelimiterRevision = "W10.B.Core.opdelim.v1"
    public static let classlessMiddleRevision = "W12.B.Core.middle.v2"
    public static let tablesRevision = "W13.B.Core.tables.v1"
    public static let tablesStretchRevision = "W13.B.Core.tables.v2"
    public static let authoringRevision = "W14.B.Core.authoring.v1"
    public static let authoringStretchRevision = "W14.B.Core.authoring.v2"
    public static let featuresRevision = "W16.B.Core.features.v1"
    public static let featuresStretchRevision = "W18.B.Core.features-stretch.v1"
    public static let featuresDisplayRevision = "W18.B.Core.features-display.v1"
    public static let featuresStretchV2Revision = "W18.B.Core.features-stretch.v2"
    public static let featuresDisplayV2Revision = "W18.B.Core.features-display.v2"
    public static let convergenceRevision = "W19.B.Core.convergence.v1"
    public static let featureTargetRevision = "W16.Core.features.target.v1"
    public static let featureStretchTargetRevision = "W18.Core.features-stretch.target.v1"
    public static let featureDisplayTargetRevision = "W18.Core.features-display.target.v1"
    public static let featureStretchV2TargetRevision = "W18.Core.features-stretch.target.v2"
    public static let featureDisplayV2TargetRevision = "W18.Core.features-display.target.v2"
    public static let maximumMarkupBytes = 8_388_608
    public let registry: RegistrySnapshot
    public let middleSpacing: CoreMiddleSpacing
    public let presentationPolicy: CorePresentationPolicy
    private let selectedFontRecipes: [String: FontAtomRecipe]
    private let selectedDotlessDefinitions: Set<PinnedBuiltinDefinition>
    private var supportsTablesPrimary: Bool {
        guard let identity = try? RegistrySnapshot.tablesPrimaryIdentity else { return false }
        return registry.identity == identity && registry.manifest.atomContractRevision == TableContract.revision
            && registry.manifest.table?.contractRevision == TableContract.revision
    }
    private var supportsTablesStretch: Bool {
        guard let identity = try? RegistrySnapshot.tablesStretchIdentity else { return false }
        return registry.identity == identity && registry.manifest.atomContractRevision == TableContract.revision
            && registry.manifest.table?.contractRevision == TableContract.revision
    }
    private var supportsAuthoringPrimary: Bool {
        registry.identity == (try? RegistrySnapshot.authoringPrimaryIdentity)
            && registry.manifest.atomContractRevision == AuthoringContract.revision
            && registry.manifest.schemaVersion == AuthoringContract.schemaVersion
            && registry.manifest.authoring?.tier == .primary
    }
    private var supportsAuthoringStretch: Bool {
        registry.identity == (try? RegistrySnapshot.authoringStretchIdentity)
            && registry.manifest.atomContractRevision == AuthoringContract.revision
            && registry.manifest.schemaVersion == AuthoringContract.schemaVersion
            && registry.manifest.authoring?.tier == .stretch
    }
    private var supportsFeatures: Bool {
        guard registry.manifest.atomContractRevision == FeatureContract.revision,
              (registry.manifest.schemaVersion == FeatureContract.schemaVersion || supportsW23Source || supportsW23RawDataLiteral || supportsW24Source),
              let selection = try? registry.featureSelection() else { return false }
        return (selection.tier == .primary && (registry.identity == (try? RegistrySnapshot.featuresPrimaryIdentity)
            || registry.identity == (try? RegistrySnapshot.featuresPrimaryDotlessIdentity)))
            || (selection.tier == .stretch && (registry.identity == (try? RegistrySnapshot.featuresStretchIdentity)
                || supportsCompatibilityStretch))
    }
    private var supportsCompatibilityStretch: Bool {
        (registry.identity == (try? RegistrySnapshot.featuresStretchDotlessIdentity)
            || registry.identity == (try? RegistrySnapshot.featuresStretchDotlessV2Identity) || supportsCompatibilityDisplay)
            && registry.manifest.atomContractRevision == FeatureContract.revision
            && registry.manifest.featureFamily?.tier == .stretch
    }
    private var supportsCompatibilityDisplay: Bool {
        (registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessIdentity)
            || registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessV2Identity) || supportsConvergenceSource || supportsW23Source || supportsW23RawDataLiteral || supportsW24Source)
            && registry.manifest.atomContractRevision == FeatureContract.revision
            && registry.manifest.featureFamily?.tier == .stretch
    }
    private var supportsConvergenceSource: Bool {
        registry.identity == (try? RegistrySnapshot.featuresConvergenceDotlessIdentity)
            && registry.manifest.atomContractRevision == FeatureContract.revision
            && registry.manifest.schemaVersion == FeatureContract.schemaVersion
            && registry.manifest.featureFamily?.tier == .stretch
    }
    /// RegistrySnapshot's E-owned constructor checks the canonical typed payload;
    /// the explicit selector remains distinct from all historical schema8 sources.
    private var supportsW23Source: Bool {
        registry.isW23CommonSource
            && registry.identity == (try? W23Contract.sourceRegistry)
            && registry.manifest.atomContractRevision == FeatureContract.revision
            && registry.manifest.featureFamily?.tier == .stretch
    }
    private var supportsW23RawDataLiteral: Bool {
        registry.isW23RawDataLiteral
            && registry.identity == (try? RawDataContract.sourceRegistry)
            && registry.manifest.atomContractRevision == FeatureContract.revision
            && registry.manifest.featureFamily?.tier == .stretch
    }
    private var supportsW24Source: Bool {
        registry.isW24EverydaySource
            && registry.identity == (try? W24Contract.sourceRegistry)
            && registry.manifest.atomContractRevision == FeatureContract.revision
            && registry.manifest.featureFamily?.tier == .stretch
    }
    /// Target selection is a policy dispatch, never a label copied onto old output.
    /// The property below retains the historical default producer behavior.
    public static let presentationRevision = "W23.M12.presentation.v3"
    public static let presentationW24Revision = "W24.M13.presentation.v3"
    public static let presentationW25Revision = "W25.M.presentation.v1"
    public static let presentationW26Revision = "W26.M.presentation.v1"
    public static let coreW24Revision = "SM07.1.3.MathMLCore.W24.v1"
    public static let core2025V2Revision = "SM06.5.MathMLCore.W24.v2"

    private var usesW25Presentation: Bool {
        presentationPolicy == .structuralW25 && supportsW24Source && middleSpacing == .classlessMiddle
    }

    public func producerRevision(for target: CoreTarget) -> String? {
        if presentationPolicy == .coreW24 || presentationPolicy == .core2025V2 {
            return supportsW24Source && middleSpacing == .classlessMiddle && target == .candidate2025
                ? (presentationPolicy == .coreW24 ? Self.coreW24Revision : Self.core2025V2Revision) : nil
        }
        if presentationPolicy == .textStylesV2 {
            return supportsW24Source && middleSpacing == .classlessMiddle && target == .presentationW23
                ? "E26.M.presentation.text.v2" : nil
        }
        if presentationPolicy == .structuralW26 {
            return supportsW24Source && middleSpacing == .classlessMiddle && target == .presentationW23
                ? Self.presentationW26Revision : nil
        }
        if presentationPolicy == .structuralW25 {
            return usesW25Presentation && target == .presentationW23 ? Self.presentationW25Revision : nil
        }
        switch target {
        case .presentationW23:
            if supportsW24Source { return Self.presentationW24Revision }
            guard supportsW23RawDataLiteral || supportsW23Source || supportsConvergenceSource || (supportsCompatibilityDisplay
                && registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessV2Identity)) else { return nil }
            return Self.presentationRevision
        case .candidate2025: return supportsConvergenceSource || supportsW23Source || supportsW23RawDataLiteral || supportsW24Source ? nil : producerRevision
        case .convergenceW19:
            guard !supportsW23Source && !supportsW23RawDataLiteral && !supportsW24Source else { return nil }
            guard supportsConvergenceSource || (supportsCompatibilityDisplay
                && registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessV2Identity)) else { return nil }
            return Self.convergenceRevision
        }
    }
    private var supportsClasslessMiddle: Bool {
        guard let identity = try? RegistrySnapshot.operatorsAndDelimitersIdentity else { return false }
        return (registry.identity == identity && registry.manifest.atomContractRevision == OperatorDelimiterContract.revision)
            || supportsTablesPrimary || supportsTablesStretch || supportsAuthoringPrimary || supportsAuthoringStretch || supportsFeatures
    }
    public var producerRevision: String {
        if presentationPolicy == .textStylesV2 && supportsW24Source && middleSpacing == .classlessMiddle {
            return "E26.M.presentation.text.v2"
        }
        if presentationPolicy == .structuralW26 && supportsW24Source && middleSpacing == .classlessMiddle {
            return Self.presentationW26Revision
        }
        if usesW25Presentation { return Self.presentationW25Revision }
        if supportsW24Source { return Self.presentationW24Revision }
        if supportsW23Source || supportsW23RawDataLiteral { return Self.presentationRevision }
        if supportsConvergenceSource { return Self.convergenceRevision }
        if supportsCompatibilityDisplay, registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessV2Identity) {
            return Self.featuresDisplayV2Revision
        }
        if supportsCompatibilityStretch, registry.identity == (try? RegistrySnapshot.featuresStretchDotlessV2Identity) {
            return Self.featuresStretchV2Revision
        }
        if supportsCompatibilityDisplay { return Self.featuresDisplayRevision }
        if supportsCompatibilityStretch { return Self.featuresStretchRevision }
        if supportsFeatures { return Self.featuresRevision }
        if supportsAuthoringStretch { return Self.authoringStretchRevision }
        if supportsAuthoringPrimary { return Self.authoringRevision }
        if supportsTablesStretch { return Self.tablesStretchRevision }
        if supportsTablesPrimary { return Self.tablesRevision }
        if middleSpacing == .classlessMiddle, supportsClasslessMiddle { return Self.classlessMiddleRevision }
        if registry.manifest.atomContractRevision == OperatorDelimiterContract.revision { return Self.operatorDelimiterRevision }
        if registry.manifest.atomContractRevision == FontStyleContract.revision { return Self.fontStyleRevision }
        if registry.manifest.atomContractRevision == SymbolAtomContract.revision { return Self.symbolsRevision }
        return registry.manifest.atomContractRevision == GreekAtomContract.revision ? Self.greekRevision : Self.revision
    }

    public init(registry: RegistrySnapshot, middleSpacing: CoreMiddleSpacing = .legacyRelations,
                presentationPolicy: CorePresentationPolicy = .released) {
        self.registry = registry
        self.middleSpacing = middleSpacing
        self.presentationPolicy = presentationPolicy
        self.selectedDotlessDefinitions = Set(registry.manifest.symbols.compactMap(\.builtinAlias).filter { $0.recipe == .dualOutputDotless })
        self.selectedFontRecipes = Dictionary(uniqueKeysWithValues: (registry.manifest.fontStyle?.recipeIDs ?? []).compactMap { id in
            FontStyleContract.recipe(id: id).map { (id, $0) }
        })
    }
    public init() throws { self.init(registry: try .firstSlice()) }

    public func export(_ notation: ValidatedNotationDocument, target: CoreTarget) throws -> CoreExportOutcome {
        try exportInternal(notation, target: target, authenticatedText: false)
    }

    public func exportText(_ compilation: AuthenticatedTextCompilation, target: CoreTarget) throws -> CoreExportOutcome {
        try exportInternal(compilation.notation, target: target, authenticatedText: true)
    }

    /// Explicit live macro route; a decoded inspection cannot select it.
    public func exportMacro(_ compilation: AuthenticatedMacroCompilation, target: CoreTarget = .presentationW23) throws -> CoreExportOutcome {
        let sharedV11 = compilation.request.selection == .sharedV11
        let sharedV15 = compilation.request.selection == .sharedV15
        let sharedV14 = compilation.request.selection == .sharedV14
        let sharedV13 = compilation.request.selection == .sharedV13
        let sharedV12 = compilation.request.selection == .sharedV12
        let sharedV10 = compilation.request.selection == .sharedV10
        let sharedV9 = compilation.request.selection == .sharedV9
        let sharedV8 = compilation.request.selection == .sharedV8
        let sharedV7 = compilation.request.selection == .sharedV7
        let sharedV6 = compilation.request.selection == .sharedV6
        let sharedV5 = compilation.request.selection == .sharedV5
        let sharedV4 = compilation.request.selection == .sharedV4
        let sharedV3 = compilation.request.selection == .sharedV3
        let sharedV2 = compilation.request.selection == .sharedV2 || sharedV3 || sharedV4 || sharedV5 || sharedV6 || sharedV7 || sharedV8 || sharedV9 || sharedV10 || sharedV11 || sharedV12 || sharedV13 || sharedV14 || sharedV15
        let shared = compilation.request.selection == .sharedV1 || sharedV2
        return try exportInternal(compilation.notation, target: target, authenticatedText: shared, authenticatedMacro: true, macroScripts: compilation.request.selection == .symbolsAndScriptsV1, macroStructures: compilation.request.selection == .structuresV1, macroExtendedStructures: compilation.request.selection == .structuresV2 || compilation.request.selection == .definitionsV1 || compilation.request.selection == .definitionsV2 || compilation.request.selection == .builtinsV1 || shared, macroDefinitions: compilation.request.selection == .definitionsV1 || compilation.request.selection == .definitionsV2 || compilation.request.selection == .builtinsV1 || shared, macroDefinitionsV2: compilation.request.selection == .definitionsV2 || compilation.request.selection == .builtinsV1 || shared, macroBuiltins: compilation.request.selection == .builtinsV1 || shared, macroShared: shared, macroSharedV2: sharedV2, macroSharedV3: sharedV3, macroSharedV4: sharedV4, macroSharedV5: sharedV5, macroSharedV6: sharedV6, macroSharedV7: sharedV7, macroSharedV8: sharedV8, macroSharedV9: sharedV9, macroSharedV10: sharedV10, macroSharedV11: sharedV11, macroSharedV12: sharedV12, macroSharedV13: sharedV13, macroSharedV14: sharedV14, macroSharedV15: sharedV15)
    }

    private func exportInternal(_ notation: ValidatedNotationDocument, target: CoreTarget,
                                authenticatedText: Bool, authenticatedMacro: Bool = false, macroScripts: Bool = false, macroStructures: Bool = false, macroExtendedStructures: Bool = false, macroDefinitions: Bool = false, macroDefinitionsV2: Bool = false, macroBuiltins: Bool = false, macroShared: Bool = false, macroSharedV2: Bool = false, macroSharedV3: Bool = false, macroSharedV4: Bool = false, macroSharedV5: Bool = false, macroSharedV6: Bool = false, macroSharedV7: Bool = false, macroSharedV8: Bool = false, macroSharedV9: Bool = false, macroSharedV10: Bool = false, macroSharedV11: Bool = false, macroSharedV12: Bool = false, macroSharedV13: Bool = false, macroSharedV14: Bool = false, macroSharedV15: Bool = false) throws -> CoreExportOutcome {
        func diagnostic(_ code: Diagnostic.Code, _ message: String, node: NotationNode? = nil, spans: [SourceSpan]? = nil) -> Diagnostic {
            .init(code: code, severity: .error, backend: .core,
                  sourceProfile: notation.draft.sources.primary.profile,
                  featureID: node?.rawDataAnnotation != nil ? "presentation-raw-data-literal"
                    : registry.manifest.atomContractRevision == FeatureContract.revision ? "core-features" : "core-first-slice",
                  spans: spans ?? node?.origin.spans ?? [], message: message)
        }
        guard notation.draft.registry == registry.identity else {
            return .unsupported([diagnostic(.resourceMismatch, "Core registry does not match notation")])
        }
        if target != .presentationW23, let owner = notation.draft.nodes.first(where: { $0.presentationIntent != nil }),
           !(target == .candidate2025 && (presentationPolicy == .coreW24 || presentationPolicy == .core2025V2) && authenticatedMacro && macroSharedV15
             && !notation.draft.nodes.contains(where: { $0.presentationIntent.map { $0.isBox || $0.enclosure != nil } == true })) {
            return .unsupported([diagnostic(.unsupportedFeature, "Color is not selected by this MathML Core policy", node: owner)])
        }
        if target != .presentationW23, notation.draft.sources.primary.profile == RawDataContract.sourceProfile,
           let owner = notation.draft.nodes.first(where: { $0.rawDataAnnotation != nil }), let record = owner.rawDataAnnotation {
            return .unsupported([diagnostic(.unsupportedFeature, "Raw data metadata requires the explicit Presentation target; historical Core targets do not drop it",
                node: owner, spans: [record.invocation, record.rawArgument, record.rawContent])])
        }
        guard let historicalProducer = producerRevision(for: target) else {
            return .unsupported([diagnostic(.resourceMismatch, "Core target requires its exact released source selection")])
        }
        let coreW24 = (presentationPolicy == .coreW24 || presentationPolicy == .core2025V2) && target == .candidate2025
        let coreV2 = presentationPolicy == .core2025V2 && target == .candidate2025
        let styledText = presentationPolicy == .textStylesV2 || macroShared
        guard !styledText || authenticatedText else {
            return .unsupported([diagnostic(.resourceMismatch, "Text style policy requires a live authenticated text compilation")])
        }
        let expandedText = authenticatedText && notation.draft.sources.primary.profile == .katex0191TextV4
        let accentText = authenticatedText && (notation.draft.sources.primary.profile == .katex0191TextV3 || expandedText)
        let unicodeText = authenticatedText && notation.draft.sources.primary.profile == .katex0191TextV2
        let outputProducer = coreW24 ? (coreV2 ? Self.core2025V2Revision : Self.coreW24Revision) : authenticatedMacro ? (macroSharedV15 ? "RC1.S2.presentation.macro.shared.v15" : macroSharedV14 ? "RC1.S2.presentation.macro.shared.v14" : macroSharedV13 ? "RC1.S2.presentation.macro.shared.v13" : macroSharedV12 ? "RC1.S2.presentation.macro.shared.v12" : macroSharedV11 ? "RC1.S2.presentation.macro.shared.v11" : macroSharedV10 ? "RC1.S2.presentation.macro.shared.v10" : macroSharedV9 ? "RC1.S2.presentation.macro.shared.v9" : macroSharedV8 ? "RC1.S2.presentation.macro.shared.v8" : macroSharedV7 ? "RC1.S2.presentation.macro.shared.v7" : macroSharedV6 ? "RC1.S2.presentation.macro.shared.v6" : macroSharedV5 ? "RC1.S2.presentation.macro.shared.v5" : macroSharedV4 ? "RC1.S2.presentation.macro.shared.v4" : macroSharedV3 ? "RC1.S2.presentation.macro.shared.v3" : macroSharedV2 ? "RC1.S2.presentation.macro.shared.v2" : macroShared ? "RC1.S2.presentation.macro.shared.v1" : macroBuiltins ? "RC1.S2.presentation.macro.builtins.v1" : macroDefinitionsV2 ? "RC1.S2.presentation.macro.definitions.v2" : macroDefinitions ? "RC1.S2.presentation.macro.definitions.v1" : macroExtendedStructures ? "RC1.S2.presentation.macro.structures.v2" : macroStructures ? "RC1.S2.presentation.macro.structures.v1" : macroScripts ? "RC1.S2.presentation.macro.symbols-scripts.v1" : "RC1.S2.presentation.macro.symbols.v1") : authenticatedText ? (expandedText ? "E26.M.presentation.text.expanded.v1" : accentText ? "E26.M.presentation.text.accent.v1" : unicodeText ? "E26.M.presentation.text.unicode.v1" : styledText ? "E26.M.presentation.text.v2" : "E26.M.presentation.text.v1") : historicalProducer
        let w26Presentation = target == .presentationW23 && (presentationPolicy == .structuralW26 || styledText)
        let w25Presentation = target == .presentationW23 && (presentationPolicy == .structuralW25 || w26Presentation)
        if supportsW24Source {
            let textV1 = notation.schemaVersion == TextCompilationContract.notationSchemaVersion
                && notation.draft.producer == .compatibilityCompiler(revision: TextCompilationContract.compilerProducer)
                && notation.draft.sources.primary.profile == .katex0191TextV1 && w26Presentation
            let textV2 = notation.schemaVersion == TextCompilationContract.unicodeNotationSchemaVersion
                && notation.draft.producer == .compatibilityCompiler(revision: TextCompilationContract.unicodeCompilerProducer)
                && notation.draft.sources.primary.profile == .katex0191TextV2 && styledText
            let textV3 = notation.schemaVersion == TextCompilationContract.accentNotationSchemaVersion
                && notation.draft.producer == .compatibilityCompiler(revision: TextCompilationContract.accentCompilerProducer)
                && notation.draft.sources.primary.profile == .katex0191TextV3 && styledText
            let textV4 = notation.schemaVersion == TextCompilationContract.expandedNotationSchemaVersion
                && notation.draft.producer == .compatibilityCompiler(revision: TextCompilationContract.expandedCompilerProducer)
                && notation.draft.sources.primary.profile == .katex0191TextV4 && styledText
            let textMatch = authenticatedText && (textV1 || textV2 || textV3 || textV4)
            let oldMatch = !authenticatedText && notation.schemaVersion == W24Contract.notationSchemaVersion
                && notation.draft.producer == .compatibilityCompiler(revision: W24Contract.compilerProducer)
                && notation.draft.sources.primary.profile == W24Contract.sourceProfile
            let macroMatch = authenticatedMacro && notation.schemaVersion == (macroSharedV15 ? MacroCompilationContract.sharedV15NotationSchemaVersion : macroSharedV14 ? MacroCompilationContract.sharedV14NotationSchemaVersion : macroSharedV13 ? MacroCompilationContract.sharedV13NotationSchemaVersion : macroSharedV12 ? MacroCompilationContract.sharedV12NotationSchemaVersion : macroSharedV11 ? MacroCompilationContract.sharedV11NotationSchemaVersion : macroSharedV10 ? MacroCompilationContract.sharedV10NotationSchemaVersion : macroSharedV9 ? MacroCompilationContract.sharedV9NotationSchemaVersion : macroSharedV8 ? MacroCompilationContract.sharedV8NotationSchemaVersion : macroSharedV7 ? MacroCompilationContract.sharedV7NotationSchemaVersion : macroSharedV6 ? MacroCompilationContract.sharedV6NotationSchemaVersion : macroSharedV5 ? MacroCompilationContract.sharedV5NotationSchemaVersion : macroSharedV4 ? MacroCompilationContract.sharedV4NotationSchemaVersion : macroSharedV3 ? MacroCompilationContract.sharedV3NotationSchemaVersion : macroSharedV2 ? MacroCompilationContract.sharedV2NotationSchemaVersion : macroShared ? MacroCompilationContract.sharedNotationSchemaVersion : macroBuiltins ? MacroCompilationContract.builtinsNotationSchemaVersion : macroDefinitionsV2 ? MacroCompilationContract.definitionsV2NotationSchemaVersion : macroDefinitions ? MacroCompilationContract.definitionsNotationSchemaVersion : macroExtendedStructures ? MacroCompilationContract.structuresV2NotationSchemaVersion : macroStructures ? MacroCompilationContract.structuresNotationSchemaVersion : macroScripts ? MacroCompilationContract.scriptsNotationSchemaVersion : MacroCompilationContract.notationSchemaVersion)
                && notation.draft.producer == .compatibilityCompiler(revision: macroSharedV15 ? MacroCompilationContract.sharedV15CompilerProducer : macroSharedV14 ? MacroCompilationContract.sharedV14CompilerProducer : macroSharedV13 ? MacroCompilationContract.sharedV13CompilerProducer : macroSharedV12 ? MacroCompilationContract.sharedV12CompilerProducer : macroSharedV11 ? MacroCompilationContract.sharedV11CompilerProducer : macroSharedV10 ? MacroCompilationContract.sharedV10CompilerProducer : macroSharedV9 ? MacroCompilationContract.sharedV9CompilerProducer : macroSharedV8 ? MacroCompilationContract.sharedV8CompilerProducer : macroSharedV7 ? MacroCompilationContract.sharedV7CompilerProducer : macroSharedV6 ? MacroCompilationContract.sharedV6CompilerProducer : macroSharedV5 ? MacroCompilationContract.sharedV5CompilerProducer : macroSharedV4 ? MacroCompilationContract.sharedV4CompilerProducer : macroSharedV3 ? MacroCompilationContract.sharedV3CompilerProducer : macroSharedV2 ? MacroCompilationContract.sharedV2CompilerProducer : macroShared ? MacroCompilationContract.sharedCompilerProducer : macroBuiltins ? MacroCompilationContract.builtinsCompilerProducer : macroDefinitionsV2 ? MacroCompilationContract.definitionsV2CompilerProducer : macroDefinitions ? MacroCompilationContract.definitionsCompilerProducer : macroExtendedStructures ? MacroCompilationContract.structuresV2CompilerProducer : macroStructures ? MacroCompilationContract.structuresCompilerProducer : macroScripts ? MacroCompilationContract.scriptsCompilerProducer : MacroCompilationContract.compilerProducer)
                && notation.draft.sources.primary.profile == W24Contract.sourceProfile && (w26Presentation || coreW24)
            guard (target == .presentationW23 && (textMatch || oldMatch || macroMatch))
                    || (coreW24 && (oldMatch || (macroSharedV15 && macroMatch))) else {
                return .unsupported([diagnostic(.resourceMismatch, coreW24
                    ? "W24 Core requires the exact everyday source schema, registry, compiler and profile"
                    : "W24 Presentation requires the exact everyday source schema, registry, compiler and profile")])
            }
        } else if supportsW23RawDataLiteral {
            guard target == .presentationW23,
                  notation.draft.producer == .compatibilityCompiler(revision: RawDataContract.compilerProducer),
                  notation.draft.sources.primary.profile == RawDataContract.sourceProfile else {
                return .unsupported([diagnostic(.resourceMismatch, "Raw data Presentation requires the exact literal pilot source, registry and compiler producer")])
            }
        } else if supportsW23Source {
            guard target == .presentationW23,
                  notation.draft.producer == .compatibilityCompiler(revision: W23Contract.compilerProducer),
                  notation.draft.sources.primary.profile == W23Contract.sourceProfile else {
                return .unsupported([diagnostic(.resourceMismatch, "W23 Presentation requires the exact common-source profile, registry and compiler producer")])
            }
        } else if target == .convergenceW19 || target == .presentationW23 {
            let sourceProducer = supportsConvergenceSource ? "W19.B.TeX.features-display.v1" : "W18.B.TeX.features-display.v2"
            guard notation.draft.producer == .compatibilityCompiler(revision: sourceProducer),
                  notation.draft.sources.primary.profile == .katex019 else {
                return .unsupported([diagnostic(.resourceMismatch, target == .presentationW23 ? "W23 Presentation pilot requires its original exact source producer/profile" : "W19 Core target requires the original exact source producer/profile")])
            }
        }
        if coreW24 && !coreV2 {
            // Admit only the notation shapes covered by the direct Core recipes.
            // Retain every original node and reject other intents instead of
            // silently dropping presentation or physical semantics.
            for node in notation.draft.nodes {
                guard node.fontScope == nil, node.mathStyle == nil, node.atomClassOverride == nil,
                      node.fontRecipe == nil, node.operatorIntent == nil, node.delimiterIntent == nil,
                      node.fenceIntent == nil, node.operatorNameAtom == nil, node.glueIntent == nil,
                      node.spaceIntent == nil, node.decorationIntent == nil, node.generalizedFractionIntent == nil,
                      node.rawDataAnnotation == nil, node.negatedRelationIntent == nil, node.textIntent == nil else {
                    return .unsupported([diagnostic(.unsupportedFeature, "Notation requires a Core policy not yet implemented for the W24 public path", node: node)])
                }
                switch node.kind {
                case .atom(let text, let role, _, let variant):
                    guard (variant == .normal || variant == .italic), role != .text,
                          node.coreText.map({ $0.utf8.elementsEqual(text.utf8) }) ?? true else {
                        return .unsupported([diagnostic(.unsupportedFeature, "Atom requires a Core policy not yet implemented for the W24 public path", node: node)])
                    }
                case .row, .group, .radical: break
                case .fraction(_, _, let style, let bar):
                    guard style == .inherited && bar else {
                        return .unsupported([diagnostic(.unsupportedFeature, "Fraction style requires a Core policy not yet implemented for the W24 public path", node: node)])
                    }
                case .scripts(_, _, _, let placement):
                    guard placement == .side else {
                        return .unsupported([diagnostic(.unsupportedFeature, "Operator limits require a Core policy not yet implemented for the W24 public path", node: node)])
                    }
                case .largeOperator, .table:
                    return .unsupported([diagnostic(.unsupportedFeature, "Notation requires a Core policy not yet implemented for the W24 public path", node: node)])
                }
            }
        }
        if coreV2 {
            // This successor admits only shapes with a reviewed standalone Core recipe.
            // Source authentication, exact registry checks and the historic policy stay intact.
            for node in notation.draft.nodes {
                let allowedOverride = node.atomClassOverride == nil || node.fontScope == .boldSymbol || (authenticatedMacro && macroSharedV15
                    && (node.stretchArrowIntent != nil || node.origin.recipeID == "macro-stacked-class"))
                var allowedText = node.textIntent == nil
                if let text = node.textIntent {
                    if text.scopeContent != nil { allowedText = true }
                    else if text.leafContent != nil || text.isMathTransition { allowedText = true }
                    else if case .macroTextGroup = text { allowedText = true }
                }
                guard allowedOverride, allowedText, node.glueIntent == nil,
                      node.spaceIntent == nil, node.rawDataAnnotation == nil, node.negatedRelationIntent == nil else {
                    return .unsupported([diagnostic(.unsupportedFeature, "Notation requires a Core successor recipe not yet implemented", node: node)])
                }
                if let decoration = node.decorationIntent, CoreFeatureCarriers.text(for: decoration.kind) == nil {
                    return .unsupported([diagnostic(.unsupportedFeature, "Decoration has no direct Core carrier", node: node)])
                }
                switch node.kind {
                case .atom(let text, let role, _, let variant):
                    let textLeaf = role == .text && node.textIntent?.leafContent != nil
                    let recipe = node.fontRecipe != nil
                    guard recipe || ((variant == .normal || variant == .italic) && (role != .text || textLeaf)
                          && (node.coreText.map({ $0.utf8.elementsEqual(text.utf8) }) ?? true)) else {
                        return .unsupported([diagnostic(.unsupportedFeature, "Atom has no reviewed Core projection", node: node)])
                    }
                case .row, .group, .radical, .largeOperator, .scripts: break
                case .fraction(_, _, let style, let bar):
                    if let fraction = node.generalizedFractionIntent {
                        let allowed: Set<FeatureFractionCommand> = [.dfrac, .tfrac, .binom, .dbinom, .tbinom, .genfrac, .over, .choose, .atop, .brace, .brack, .above]
                        guard allowed.contains(fraction.command) else {
                            return .unsupported([diagnostic(.unsupportedFeature, "Fraction has no reviewed Core successor recipe", node: node)])
                        }
                    } else if style != .inherited || !bar {
                        return .unsupported([diagnostic(.unsupportedFeature, "Fraction style has no reviewed Core successor recipe", node: node)])
                    }
                case .table(_, let intent):
                    // Only closed enum-derived alignment is emitted as inline CSS.
                    // Rules, custom spacing and tags need further recipes.
                    guard [.matrix, .pmatrix, .bmatrix, .Bmatrix, .vmatrix, .Vmatrix, .smallmatrix,
                           .matrixStar, .pmatrixStar, .bmatrixStar, .BmatrixStar, .vmatrixStar, .VmatrixStar,
                           .array, .darray, .cases, .dcases, .rcases, .drcases,
                           .subarray, .aligned, .gathered, .alignedat].contains(intent.environment),
                          intent.authoring?.isEmpty != false, intent.stretch == nil,
                          intent.rowTags.isEmpty, intent.rowSuppressions.isEmpty else {
                        return .unsupported([diagnostic(.unsupportedFeature, "Table requires rules, tags or spacing outside the standalone Core recipe", node: node)])
                    }
                }
            }
        }
        guard middleSpacing == .legacyRelations || supportsClasslessMiddle else {
            return .unsupported([diagnostic(.resourceMismatch, "Classless middle Core policy requires the exact operator/delimiter selection")])
        }
        var presentationGaps: [NodeID: CoreW23DisplayGaps.Plan] = [:]
        var presentationRules: [NodeID: CoreW26TableRules.Plan] = [:]
        let featureContext = registry.manifest.atomContractRevision == FeatureContract.revision
        guard !featureContext || (supportsFeatures && middleSpacing == .classlessMiddle) else {
            return .unsupported([diagnostic(.resourceMismatch, "Feature Core requires the exact released selection and explicit classlessMiddle policy")])
        }
        let authoringContext = registry.manifest.atomContractRevision == AuthoringContract.revision || featureContext
        let tableContext = registry.manifest.atomContractRevision == TableContract.revision || authoringContext
        guard !tableContext || ((supportsTablesPrimary || supportsTablesStretch || supportsAuthoringPrimary || supportsAuthoringStretch || supportsFeatures) && middleSpacing == .classlessMiddle) else {
            return .unsupported([diagnostic(.resourceMismatch, supportsAuthoringStretch
                ? "Stretch authoring Core requires the exact stretch selection and explicit classlessMiddle policy"
                : (supportsTablesStretch
                    ? "Stretch table Core requires the exact stretch selection and explicit classlessMiddle policy"
                    : "Table Core requires the exact primary table selection and explicit classlessMiddle policy"))])
        }
        let operatorContext = tableContext || registry.manifest.atomContractRevision == OperatorDelimiterContract.revision
        let fontContext = operatorContext || registry.manifest.atomContractRevision == FontStyleContract.revision
        let symbolContext = fontContext || registry.manifest.atomContractRevision == SymbolAtomContract.revision
        guard notation.draft.atomContractRevision == (featureContext ? FeatureContract.revision : (authoringContext ? AuthoringContract.revision : (tableContext ? TableContract.revision : (operatorContext ? OperatorDelimiterContract.revision : (fontContext ? FontStyleContract.revision
            : (symbolContext ? SymbolAtomContract.revision : nil)))))),
              !symbolContext || notation.schemaVersion == (authenticatedMacro ? (macroSharedV15 ? MacroCompilationContract.sharedV15NotationSchemaVersion : macroSharedV14 ? MacroCompilationContract.sharedV14NotationSchemaVersion : macroSharedV13 ? MacroCompilationContract.sharedV13NotationSchemaVersion : macroSharedV12 ? MacroCompilationContract.sharedV12NotationSchemaVersion : macroSharedV11 ? MacroCompilationContract.sharedV11NotationSchemaVersion : macroSharedV10 ? MacroCompilationContract.sharedV10NotationSchemaVersion : macroSharedV9 ? MacroCompilationContract.sharedV9NotationSchemaVersion : macroSharedV8 ? MacroCompilationContract.sharedV8NotationSchemaVersion : macroSharedV7 ? MacroCompilationContract.sharedV7NotationSchemaVersion : macroSharedV6 ? MacroCompilationContract.sharedV6NotationSchemaVersion : macroSharedV5 ? MacroCompilationContract.sharedV5NotationSchemaVersion : macroSharedV4 ? MacroCompilationContract.sharedV4NotationSchemaVersion : macroSharedV3 ? MacroCompilationContract.sharedV3NotationSchemaVersion : macroSharedV2 ? MacroCompilationContract.sharedV2NotationSchemaVersion : macroShared ? MacroCompilationContract.sharedNotationSchemaVersion : macroBuiltins ? MacroCompilationContract.builtinsNotationSchemaVersion : macroDefinitionsV2 ? MacroCompilationContract.definitionsV2NotationSchemaVersion : macroDefinitions ? MacroCompilationContract.definitionsNotationSchemaVersion : macroExtendedStructures ? MacroCompilationContract.structuresV2NotationSchemaVersion : macroStructures ? MacroCompilationContract.structuresNotationSchemaVersion : macroScripts ? MacroCompilationContract.scriptsNotationSchemaVersion : MacroCompilationContract.notationSchemaVersion) : authenticatedText ? (expandedText ? TextCompilationContract.expandedNotationSchemaVersion : accentText ? TextCompilationContract.accentNotationSchemaVersion : unicodeText ? TextCompilationContract.unicodeNotationSchemaVersion : TextCompilationContract.notationSchemaVersion) : supportsW24Source ? W24Contract.notationSchemaVersion : (featureContext ? FeatureContract.schemaVersion : (authoringContext ? AuthoringContract.schemaVersion : (tableContext ? TableContract.schemaVersion : (operatorContext ? OperatorDelimiterContract.schemaVersion : (fontContext ? FontStyleContract.schemaVersion : SymbolAtomContract.schemaVersion)))))) else {
            return .unsupported([diagnostic(.resourceMismatch, "Core notation/registry atom contracts differ")])
        }
        if authenticatedText && !styledText {
            for node in notation.draft.nodes {
                if case .scope(let command, _, _, _) = node.textIntent, command != .text {
                    return .unsupported([diagnostic(.unsupportedFeature, "Text style output is not yet represented by this Presentation policy", node: node)])
                }
            }
        }
        if operatorContext {
            for node in notation.draft.nodes {
                for expansion in node.origin.expansions {
                    if let definition = expansion.pinnedDefinition, definition.recipe == .dualOutputDotless {
                        guard registry.identity == (try? RegistrySnapshot.featuresPrimaryDotlessIdentity) || supportsCompatibilityStretch,
                              selectedDotlessDefinitions.contains(definition) else {
                            return .unsupported([diagnostic(.resourceMismatch, "Dotless provenance is outside this exact Core selection", node: node)])
                        }
                    }
                }
                if let decoration = node.decorationIntent,
                   !featureContext || (!decoration.kind.isPrimary && !supportsCompatibilityStretch)
                    || registry.manifest.featureFamily?.decorations.contains(decoration.kind) != true {
                    return .unsupported([diagnostic(.unsupportedFeature, "Decoration is outside the implemented primary Core target", node: node)])
                }
                if let fraction = node.generalizedFractionIntent,
                   !featureContext || (!fraction.command.isPrimary && !supportsCompatibilityStretch)
                    || registry.manifest.featureFamily?.fractions.contains(fraction.command) != true {
                    return .unsupported([diagnostic(.unsupportedFeature, "Fraction is outside the implemented primary Core target", node: node)])
                }
                if let space = node.spaceIntent, !authoringContext || space.isNegative {
                    return .unsupported([diagnostic(.unsupportedFeature, "Explicit spacing is outside this Core selection", node: node)])
                }
                if case .table(let rows, let intent) = node.kind, let a = intent.authoring, !a.isEmpty {
                    let origins = a.rowDistances.map(\.origin) + a.horizontalRules.map(\.origin) + a.verticalRules.map(\.origin)
                    if target == .presentationW23 {
                        do {
                            if w26Presentation {
                                if !a.horizontalRules.isEmpty || !a.verticalRules.isEmpty {
                                    presentationRules[node.id] = try CoreW26TableRules.plan(rows: rows, intent: intent)
                                }
                                if !a.rowDistances.isEmpty {
                                    presentationGaps[node.id] = try CoreW23DisplayGaps.plan(rows: rows, intent: intent, style: .display, permitsRules: true)
                                }
                            } else {
                                presentationGaps[node.id] = try CoreW23DisplayGaps.plan(rows: rows, intent: intent, style: .display)
                            }
                        } catch let failure as CoreW26TableRules.Failure {
                            return .unsupported([diagnostic(.unsupportedFeature, failure.message, node: node, spans: origins.flatMap(\.spans))])
                        } catch let failure as CoreW23DisplayGaps.Failure {
                            return .unsupported([diagnostic(.unsupportedFeature, failure.message, node: node, spans: origins.flatMap(\.spans))])
                        } catch let failure as CoreConvergenceLength.Failure {
                            return .unsupported([diagnostic(.unsupportedFeature, failure.message, node: node, spans: origins.flatMap(\.spans))])
                        }
                    } else {
                        return .unsupported([diagnostic(.unsupportedFeature, "Authored row distances and rules have no reviewed finite Core target", node: node,
                            spans: origins.flatMap(\.spans))])
                    }
                }
                if case .table(_, let intent) = node.kind,
                   !tableContext || registry.tableEnvironment(named: intent.environment.rawValue) != intent.environment {
                    return .unsupported([diagnostic(.resourceMismatch, "Table environment is outside this exact selection", node: node)])
                }
                if let intent = node.operatorIntent, registry.operatorDefinition(for: intent.definitionID) == nil {
                    return .unsupported([diagnostic(.resourceMismatch, "Operator is outside this exact selection", node: node)])
                }
                if let intent = node.delimiterIntent {
                    guard registry.delimiterDefinition(for: intent.definitionID) != nil else {
                        return .unsupported([diagnostic(.resourceMismatch, "Delimiter is outside this exact selection", node: node)])
                    }
                    if case .fixed(let command, _) = intent.size, registry.fixedDelimiterCommand(for: command) == nil {
                        return .unsupported([diagnostic(.resourceMismatch, "Fixed delimiter command is outside this selection", node: node)])
                    }
                }
            }
        }
        let nodes = Dictionary(uniqueKeysWithValues: notation.draft.nodes.map { ($0.id, $0) })
        let presentationColors = PresentationPaint.resolved(notation)
        // Only actual text leaves receive text styling. A math transition resets
        // the text scope, so CSS never leaks into its mathematical subtree.
        var textLeafStyles: [NodeID: TextStyleIntent] = [:]
        if styledText {
            var pending: [(NodeID, TextStyleIntent?)] = [(notation.draft.root, nil)]
            while let (id, inherited) = pending.popLast() {
                guard let node = nodes[id] else { return .failed([diagnostic(.invalidNotation, "Missing styled text node")]) }
                var current = inherited
                if let scope = node.textIntent?.scopeContent { current = scope.effectiveStyle }
                if node.textIntent?.isMathTransition == true { current = nil }
                if node.textIntent?.leafContent != nil, let current {
                    if let inherited = current.inheritedMathFont, ![MathAlphabet.roman, .bold, .textItalic, .sans, .sansItalic, .typewriter].contains(inherited) {
                        return .unsupported([diagnostic(.unsupportedFeature, "Inherited math font has no selected text style policy", node: node)])
                    }
                    textLeafStyles[id] = current
                }
                guard node.kind.children.count <= notation.budgets.nodes - pending.count else {
                    return .failed([diagnostic(.resourceExhausted, "Styled text traversal budget exhausted", node: node)])
                }
                for child in node.kind.children.reversed() { pending.append((child, current)) }
            }
        }
        func atomClass(_ id: NodeID) -> AtomClass {
            var current = id
            while let node = nodes[current] {
                if authenticatedText, node.textIntent?.scopeContent != nil { return .ordinary }
                if featureContext, let decoration = node.decorationIntent {
                    return decoration.kind.recipe == .brace ? .inner : .ordinary
                }
                if operatorContext, node.operatorIntent != nil { return .operator }
                if operatorContext, node.fenceIntent != nil { return .inner }
                if fontContext, let override = node.atomClassOverride { return override }
                switch node.kind {
                case .atom(_, _, let kind, _): return kind
                case .largeOperator: return .operator
                case .scripts(let base, _, _, _): current = base
                case .group(let body) where fontContext && (node.fontScope != nil || node.mathStyle != nil): current = body
                case .row(let children) where fontContext && children.count == 1 && node.presentationIntent?.enclosure == nil: current = children[0]
                default: return .ordinary
                }
            }
            return .ordinary // Structural validation excludes missing/cyclic children.
        }
        func transparent(_ node: NotationNode) -> Bool {
            guard fontContext, node.atomClassOverride == nil, node.operatorIntent == nil,
                  node.fenceIntent == nil, node.glueIntent == nil, node.spaceIntent == nil,
                  node.decorationIntent == nil, node.generalizedFractionIntent == nil, node.presentationIntent?.isBox != true, node.presentationIntent?.enclosure == nil,
                  !(authenticatedText && node.textIntent != nil) else { return false }
            switch node.kind {
            // Validated raw annotations are one-body rows. Metadata must not
            // introduce a group barrier or change body class/style/spacing.
            case .row: return true
            case .group: return node.fontScope != nil || node.mathStyle != nil
            default: return false
            }
        }
        func mathList(_ children: [NodeID], style: MathStyle, context: CoreListContext? = nil,
                      forcedClass: AtomClass? = nil) -> [CoreEvent] {
            if fontContext {
                let resolved: CoreListContext
                if let context { resolved = context }
                else {
                    // Font and style scopes participate in the containing math
                    // list. Authored groups and boldsymbol remain atomic barriers.
                    var stack = children.reversed().map { ($0, style) }
                    var flat: [(NodeID, MathStyle)] = []
                    while let (id, inherited) = stack.popLast(), let node = nodes[id] {
                        let active = node.mathStyle ?? inherited
                        if operatorContext, node.glueIntent != nil || node.spaceIntent != nil { continue }
                        if transparent(node) {
                            stack.append(contentsOf: node.kind.children.reversed().map { ($0, active) })
                        } else { flat.append((id, active)) }
                    }
                    var classes: [AtomClass]
                    var backendClasses: [CoreSpacingClass]?
                    if middleSpacing == .classlessMiddle {
                        var entries = CoreMathList.effectiveClasses(flat.map { id, _ in
                            nodes[id]?.delimiterIntent?.side == .middle
                                ? CoreSpacingClass.classlessMiddle : .atom(atomClass(id))
                        })
                        if flat.count == 1, let forcedClass { entries[0] = .atom(forcedClass) }
                        // Serialized semantic metadata remains the authored class.
                        classes = entries.enumerated().map { $0.element.atomClass ?? atomClass(flat[$0.offset].0) }
                        backendClasses = entries
                    } else {
                        classes = CoreMathList.effectiveClasses(flat.map { atomClass($0.0) })
                        if flat.count == 1, let forcedClass { classes[0] = forcedClass }
                    }
                    var effective: [NodeID: AtomClass] = [:], spaces: [NodeID: Int] = [:]
                    for index in flat.indices {
                        effective[flat[index].0] = classes[index]
                        if index > 0 {
                            if let backendClasses {
                                spaces[flat[index].0] = CoreMathList.mu(between: backendClasses[index - 1], and: backendClasses[index], style: flat[index].1)
                            } else {
                                spaces[flat[index].0] = CoreMathList.mu(between: classes[index - 1], and: classes[index], style: flat[index].1)
                            }
                        }
                    }
                    resolved = .init(classes: effective, spaces: spaces)
                }
                return children.flatMap { id -> [CoreEvent] in
                    if let node = nodes[id], transparent(node) { return [.node(id, style, listContext: resolved)] }
                    var events: [CoreEvent] = []
                    if let mu = resolved.spaces[id], mu > 0 { events.append(.space(mu)) }
                    events.append(.node(id, style, effectiveClass: resolved.classes[id]))
                    return events
                }
            }
            let classes = CoreMathList.effectiveClasses(children.map(atomClass))
            var result: [CoreEvent] = []
            for index in children.indices {
                if index > 0 {
                    let mu = CoreMathList.mu(between: classes[index - 1], and: classes[index], style: style)
                    if mu > 0 { result.append(.space(mu)) }
                }
                result.append(.node(children[index], style, effectiveClass: classes[index]))
            }
            return result
        }
        var roundedLengthSpans: [SourceSpan] = []
        var current: NotationNode?
        do {
            let operatorAlphabets = supportsW24Source ? try Self.presentationOperatorAlphabets(notation) : [:]
            var writer = XMLWriter(maximum: Self.maximumMarkupBytes)
            let source = notation.draft.sources.primary
            let display = notation.draft.mode == .display
            let presentationAttributes = target == .presentationW23
                ? " data-rhoe-presentation=\"" + outputProducer + "\" data-mathml-target=\""
                    + target.rawValue + "\" data-mathml-classification=\"PresentationMathML\"" : ""
            try writer.append("<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\"" + (display ? "block" : "inline")
                + "\" data-source-profile=\"" + XMLWriter.escape(source.profile.rawValue)
                + "\" data-registry=\"" + XMLWriter.escape(notation.draft.registry.revision)
                + "\" data-registry-sha256=\"" + notation.draft.registry.digest.hex + "\"" + presentationAttributes + "><semantics>")
            let rawOwners: [NodeID] = supportsW23RawDataLiteral
                ? notation.draft.nodes.compactMap { $0.rawDataAnnotation == nil ? nil : $0.id } : []
            var events: [CoreEvent] = [.raw("</semantics></math>")]
            events += rawOwners.reversed().map { .rawDataAnnotation($0) }
            events += [.raw("<annotation encoding=\"application/x-tex\">" + (try XMLWriter.escape(source.text)) + "</annotation>"),
                .node(notation.draft.root, display ? .display : .text)]
            var elementCount = 3 // math, semantics, source annotation
            while let event = events.popLast() {
                switch event {
                case .raw(let text): try writer.append(text)
                case .rawDataAnnotation(let id):
                    guard target == .presentationW23, supportsW23RawDataLiteral,
                          let owner = nodes[id], let record = owner.rawDataAnnotation else {
                        throw CoreFailure.unsupported("Missing exact literal raw annotation owner/context")
                    }
                    current = owner
                    elementCount += 1
                    guard elementCount <= notation.budgets.drawOperations else {
                        throw CoreFailure.exhausted("Raw JSON annotation element budget exhausted")
                    }
                    // Encode the public DTO directly. Attribute arrays retain
                    // B's exact order and byte-distinct names/values. No source
                    // normalization, HTML attributes, CSS or URLs are applied.
                    let payload = try InspectionEncoding.encode(record)
                    guard payload.count <= Self.maximumMarkupBytes else {
                        throw CoreFailure.exhausted("Raw JSON annotation payload exceeds the markup ceiling")
                    }
                    try writer.append("<annotation encoding=\"" + (try XMLWriter.escape(RawDataContract.annotationEncoding))
                        + "\" data-owner-node=\"\(id.rawValue)\">")
                    try writer.append(try XMLWriter.escape(String(decoding: payload, as: UTF8.self)))
                    try writer.append("</annotation>")
                case .space(let mu):
                    elementCount += 1
                    guard elementCount <= notation.budgets.drawOperations else {
                        throw CoreFailure.exhausted("Core spacing element budget exhausted")
                    }
                    try writer.append("<mspace width=\"" + CoreMathList.width(forMu: mu) + "\" data-tex-mu=\"\(mu)\"></mspace>")
                case .node(let id, let inheritedStyle, let effectiveClass, let listContext):
                    guard let node = nodes[id] else { throw CoreFailure.unsupported("Missing validated node") }
                    current = node
                    let style = fontContext ? (node.mathStyle ?? inheritedStyle) : inheritedStyle
                    elementCount += 1
                    guard elementCount <= notation.budgets.drawOperations else {
                        throw CoreFailure.exhausted("Core element budget exhausted")
                    }
                    let origin = String(decoding: try InspectionEncoding.encode(node.origin), as: UTF8.self)
                    var attributes = " data-node=\"\(id.rawValue)\" data-origin=\"" + (try XMLWriter.escape(origin)) + "\""
                    if let color = presentationColors[id] { attributes += " mathcolor=\"" + color.cssHex + "\"" }
                    if fontContext {
                        if let alphabet = node.fontScope { attributes += " data-font-scope=\"" + alphabet.rawValue + "\"" }
                        if let override = node.atomClassOverride {
                            attributes += " data-atom-class-override=\"" + override.rawValue + "\""
                            attributes += " data-effective-atom-class=\"" + (effectiveClass ?? (override == .binary ? .ordinary : override)).rawValue + "\""
                        }
                        if let explicit = node.mathStyle {
                            let level = explicit == .script ? "1" : (explicit == .scriptScript ? "2" : "0")
                            attributes += " displaystyle=\"" + (explicit == .display ? "true" : "false") + "\" scriptlevel=\"" + level + "\""
                            if target == .presentationW23 {
                                // Authored TeX style replaces the complete style,
                                // including its cramped flag. Generated wrappers
                                // have no node.mathStyle and must keep inheritance.
                                attributes += " data-rhoe-authored-style=\"" + explicit.rawValue + "\""
                            }
                        }
                    }
                    let tag: String
                    var content: [CoreEvent] = []
                    if let intent = node.operatorIntent, operatorContext {
                        attributes += " data-operator-id=\"" + (try XMLWriter.escape(intent.definitionID)) + "\""
                    }
                    switch node.kind {
                    case .atom(let text, let role, let atomClass, let variant):
                        attributes += " data-atom-class=\"" + atomClass.rawValue + "\" data-atom-role=\"" + role.rawValue + "\""
                        // Model authenticates the finite canonical relation and
                        // original typed provenance only in this exact W24 tuple.
                        let selectedRelation = supportsW24Source && node.negatedRelationIntent != nil
                        if let relation = node.negatedRelationIntent {
                            guard selectedRelation, text.utf8.elementsEqual(relation.kind.logicalText.utf8),
                                  role == .symbol, atomClass == .relation, variant == .normal else {
                                throw CoreFailure.unsupported("Negated relation is outside its exact logical Presentation selection")
                            }
                            attributes += " data-rhoe-relation-kind=\"" + relation.kind.rawValue + "\""
                        }
                        if operatorContext, let name = node.operatorNameAtom {
                            guard let glyph = OperatorDelimiterContract.glyphRecipe(id: name.glyphRecipeID),
                                  registry.manifest.operatorDelimiter?.glyphRecipeIDs.contains(glyph.id) == true,
                                  let key = glyph.nameKey, key.sourceText.utf8.elementsEqual(name.sourceText.utf8),
                                  key.normalizedText.utf8.elementsEqual(name.normalizedText.utf8),
                                  text.utf8.elementsEqual(name.sourceText.utf8), atomClass == .ordinary else {
                                throw CoreFailure.unsupported("Operator-name glyph/source identity differs from this selection")
                            }
                            tag = "mi"; attributes += " mathvariant=\"normal\" data-name-glyph=\"" + (try XMLWriter.escape(glyph.id)) + "\""
                            content = [.raw(try XMLWriter.escape(name.normalizedText))]
                            break
                        }
                        if operatorContext, let delimiter = node.delimiterIntent, let definition = delimiter.definition {
                            attributes += " data-delimiter-id=\"" + (try XMLWriter.escape(definition.id))
                                + "\" data-delimiter-side=\"" + delimiter.side.rawValue + "\""
                            if definition.logicalText.isEmpty {
                                tag = "mspace"
                                attributes += " width=\"" + (delimiter.nullPolicy == .zero ? "0em" : "0.12em")
                                    + "\" data-null-policy=\"" + delimiter.nullPolicy.rawValue + "\""
                            } else {
                                tag = "mo"
                                let fence: Bool
                                if w25Presentation, case .fixed(_, _) = delimiter.size {
                                    // Pinned delimsizing.ts: only fixed mopen/mclose
                                    // act as fences; mord/mrel explicitly disable it.
                                    fence = delimiter.atomClass == .open || delimiter.atomClass == .close
                                } else { fence = true }
                                attributes += " fence=\"" + (fence ? "true" : "false")
                                    + "\" symmetric=\"true\" lspace=\"0em\" rspace=\"0em\""
                                var fixedSize: Int?
                                switch delimiter.size {
                                case .fixed(_, let size): fixedSize = size
                                case .automatic(_, let participates):
                                    if delimiter.side == .middle && !participates { fixedSize = 1 }
                                }
                                attributes += " stretchy=\"true\""
                                if let fixedSize {
                                    let lengths = ["0em", "1.2em", "1.8em", "2.4em", "3em"]
                                    attributes += " minsize=\"" + lengths[fixedSize] + "\" maxsize=\"" + lengths[fixedSize] + "\""
                                }
                                content = [.raw(try XMLWriter.escape(definition.logicalText))]
                            }
                            break
                        }
                        if fontContext, let recipe = node.fontRecipe {
                            guard selectedFontRecipes[recipe.id] == recipe,
                                  text.utf8.elementsEqual(recipe.physicalText.utf8),
                                  role == recipe.source.role, atomClass == recipe.source.atomClass,
                                  variant == recipe.source.variant,
                                  !recipe.logicalText.unicodeScalars.contains(where: {
                                      (0xe000...0xf8ff).contains($0.value) || (0xf0000...0xffffd).contains($0.value)
                                          || (0x100000...0x10fffd).contains($0.value)
                                  }) else { throw CoreFailure.unsupported("Font recipe is outside this exact registry or lacks portable logical text") }
                            switch (role, atomClass) {
                            case (.identifier, .ordinary):
                                tag = "mi"
                                if recipe.coreLetterStyle == .normal { attributes += " mathvariant=\"normal\"" }
                            case (.number, .ordinary): tag = "mn"
                            case (.text, .ordinary): tag = "mtext"
                            case (.symbol, _): tag = "mo"
                            default: throw CoreFailure.unsupported("Font source role/class has no direct Core token recipe")
                            }
                            let effective = effectiveClass ?? (atomClass == .binary ? .ordinary : atomClass)
                            attributes += " data-effective-atom-class=\"" + effective.rawValue + "\""
                            attributes += " data-font-recipe=\"" + (try XMLWriter.escape(recipe.id)) + "\""
                            attributes += " data-physical-face=\"" + recipe.physicalFace.rawValue + "\" data-metric-face=\"" + recipe.metricFace.rawValue + "\""
                            if tag == "mo" {
                                let form = effective == .binary || effective == .relation || effective == .inner ? "infix"
                                    : (atomClass == .punctuation || atomClass == .close ? "postfix" : "prefix")
                                attributes += " form=\"" + form + "\" lspace=\"0em\" rspace=\"0em\" stretchy=\"false\" largeop=\"false\" movablelimits=\"false\""
                                if atomClass == .open || atomClass == .close { attributes += " fence=\"true\"" }
                                if atomClass == .punctuation { attributes += " separator=\"true\"" }
                            }
                            content = [.raw(try XMLWriter.escape(recipe.logicalText))]
                            break
                        }
                        let selectedTextLeaf: Bool
                        if authenticatedText, node.textIntent?.leafContent != nil { selectedTextLeaf = true }
                        else { selectedTextLeaf = false }
                        if symbolContext && !selectedTextLeaf {
                            guard selectedRelation || registry.manifest.symbols.contains(where: {
                                $0.text.utf8.elementsEqual(text.utf8) && $0.role == role && $0.atomClass == atomClass
                                    && $0.variant == variant && $0.compatibilityFace == node.compatibilityFace
                                    && Self.sameBytes($0.coreText, node.coreText)
                            }) else { throw CoreFailure.unsupported("Atom semantic/physical tuple is absent from the symbol registry") }
                            // A font-specific PUA or an AMS Latin glyph is not a
                            // portable semantic Unicode recipe. Await an explicit
                            // reviewed Core meaning instead of exporting a lie.
                            let semanticText = node.coreText ?? text
                            let portable = !semanticText.unicodeScalars.contains {
                                (0xe000...0xf8ff).contains($0.value) || (0xf0000...0xffffd).contains($0.value)
                                    || (0x100000...0x10fffd).contains($0.value)
                            }
                            let directScalar = semanticText.unicodeScalars.count == 1
                                && semanticText.unicodeScalars.allSatisfy {
                                    !(0x300...0x36f).contains($0.value)
                                        && !(node.compatibilityFace == .amsRegular && (65...90).contains($0.value))
                                }
                            // A reviewed finite Core string can carry an exact
                            // Unicode variation/combining sequence. Never invent
                            // one from a physical PUA glyph or source spelling.
                            guard portable && (node.coreText != nil || directScalar) else {
                                throw CoreFailure.unsupported("Symbol needs an explicit portable Core text/composition recipe")
                            }
                            let effective = effectiveClass ?? (atomClass == .binary ? .ordinary : atomClass)
                            attributes += " data-effective-atom-class=\"" + effective.rawValue + "\""
                        }
                        if let face = node.compatibilityFace {
                            guard (symbolContext
                                ? SymbolAtomContract.admits(text: text, role: role, atomClass: atomClass, variant: variant, compatibilityFace: face, coreText: node.coreText)
                                : (registry.manifest.atomContractRevision == GreekAtomContract.revision
                                    && face.admits(text: text, role: role, atomClass: atomClass, variant: variant))),
                                  registry.manifest.symbols.contains(where: {
                                      $0.text.utf8.elementsEqual(text.utf8) && $0.role == role
                                          && $0.atomClass == atomClass && $0.variant == variant
                                          && $0.compatibilityFace == face && Self.sameBytes($0.coreText, node.coreText)
                                  }) else {
                                throw CoreFailure.unsupported("Explicit atom face/semantic tuple is outside this registry's closed physical/semantic recipes")
                            }
                            // Inspection metadata, not CSS or a physical-font dependency.
                            attributes += " data-compatibility-face=\"" + face.rawValue + "\""
                        }
                        guard variant == .normal || variant == .italic else {
                            throw CoreFailure.unsupported("Math variant \(variant.rawValue) needs an admitted Unicode/CSS recipe")
                        }
                        switch (role, atomClass, variant) {
                        case (.identifier, .ordinary, .italic):
                            guard text.unicodeScalars.count == 1, let scalar = text.unicodeScalars.first,
                                  (65...90).contains(scalar.value) || (97...122).contains(scalar.value)
                                    || node.compatibilityFace != nil else {
                                throw CoreFailure.unsupported("Italic identifier requires a Latin scalar or an explicit closed Greek recipe")
                            }
                            tag = "mi"
                        case (.identifier, .ordinary, .normal): tag = "mi"; attributes += " mathvariant=\"normal\""
                        case (.number, .ordinary, .normal): tag = "mn"
                        case (.text, .ordinary, .normal):
                            tag = "mtext"
                            if let selected = textLeafStyles[node.id], !coreV2 || selected != TextStyleIntent() {
                                let family = selected.family == .sans || selected.inheritedMathFont == .sans || selected.inheritedMathFont == .sansItalic ? "sans-serif" : selected.family == .monospace || selected.inheritedMathFont == .typewriter ? "monospace" : "serif"
                                let weight = selected.weight == .bold || selected.inheritedMathFont == .bold ? "bold" : "normal"
                                let shape = selected.shape == .italic || selected.inheritedMathFont == .textItalic || selected.inheritedMathFont == .sansItalic ? "italic" : "normal"
                                attributes += " style=\"font-family:" + family + ";font-weight:" + weight + ";font-style:" + shape + "\""
                            }
                        case (.symbol, .ordinary, .normal) where symbolContext: tag = "mo"
                        case (.symbol, .ordinary, .normal): tag = "mi"; attributes += " mathvariant=\"normal\""
                        case (.symbol, .binary, .normal), (.symbol, .relation, .normal):
                            guard selectedRelation || registry.manifest.symbols.contains(where: {
                                $0.text == text && $0.role == role && $0.atomClass == atomClass && $0.variant == variant
                            }) else {
                                throw CoreFailure.unsupported("Operator text/class has no admitted Core dictionary mapping")
                            }
                            tag = "mo"
                        case (.symbol, .open, .normal), (.symbol, .close, .normal):
                            tag = "mo"; attributes += " fence=\"true\" stretchy=\"false\""
                        case (.symbol, .punctuation, .normal): tag = "mo"; attributes += " separator=\"true\""
                        case (.symbol, .operator, .normal):
                            tag = "mo"; attributes += " largeop=\"false\" movablelimits=\"false\""
                        case (.symbol, .inner, .normal) where symbolContext: tag = "mo"
                        default: throw CoreFailure.unsupported("Atom role/class/variant combination has no admitted Core recipe")
                        }
                        if symbolContext && tag == "mo" {
                            // Spacing comes from source classes, not the browser's
                            // unrelated dictionary entry for this Unicode glyph.
                            let effective = effectiveClass ?? (atomClass == .binary ? .ordinary : atomClass)
                            let form = effective == .binary || effective == .relation || effective == .inner ? "infix"
                                : (atomClass == .punctuation || atomClass == .close ? "postfix" : "prefix")
                            attributes += " form=\"" + form + "\" lspace=\"0em\" rspace=\"0em\""
                            if atomClass != .open && atomClass != .close { attributes += " stretchy=\"false\"" }
                            if atomClass != .operator { attributes += " largeop=\"false\" movablelimits=\"false\"" }
                        }
                        content = [.raw(try XMLWriter.escape(node.coreText ?? text))]
                    case .row(let children):
                        if let enclosure = node.presentationIntent?.enclosure {
                            guard target == .presentationW23, children.count == 1 else { throw CoreFailure.unsupported("Enclosure is outside this MathML policy") }
                            tag = "menclose"; attributes += " notation=\"" + enclosure.mathMLNotation + "\""
                            content = [.node(children[0], style)]
                            break
                        }
                        if let box = node.presentationIntent, box.isBox {
                            guard target == .presentationW23, children.count == 1 else { throw CoreFailure.unsupported("Color box is outside this MathML policy") }
                            if box.usesForegroundBorder {
                                tag = "menclose"; attributes += " notation=\"box\""
                            } else {
                                tag = "mpadded"
                                attributes += " mathbackground=\"" + box.color.cssHex + "\" width=\"+6pt\" height=\"+6pt\" lspace=\"3pt\" voffset=\"3pt\""
                                if let border = box.borderColor { attributes += " style=\"border: 0.04em solid " + border.cssHex + "\"" }
                            }
                            content = [.node(children[0], style)]
                            break
                        }
                        if let accent = node.textIntent?.groupedAccent {
                            let command = accent.command
                            guard target == .presentationW23, macroSharedV15,
                                  let scalar = UnicodeScalar(command.presentationScalar) else {
                                throw CoreFailure.unsupported("Grouped text accent is outside this MathML policy")
                            }
                            elementCount += 2
                            guard elementCount <= notation.budgets.drawOperations else { throw CoreFailure.exhausted("Text accent element budget exhausted") }
                            tag = "mover"; attributes += " accent=\"true\""
                            content = [.raw("<mrow>")] + children.map { .node($0, style) }
                                + [.raw("</mrow>"), .raw("<mo>" + (try XMLWriter.escape(String(scalar))) + "</mo>")]
                            break
                        }
                        if let arrow = node.stretchArrowIntent {
                            guard children.count == (arrow.hasLower ? 2 : 1) else { throw CoreFailure.unsupported("Invalid stretch-arrow labels") }
                            if coreV2 {
                                tag = arrow.hasLower ? "munderover" : "mover"
                                elementCount += arrow.hasLower ? 7 : 4
                                guard elementCount <= notation.budgets.drawOperations else { throw CoreFailure.exhausted("Stretch-arrow element budget exhausted") }
                                let carrier = "<mo stretchy=\"true\" minsize=\"3em\">" + (try XMLWriter.escape(arrow.command.scalar)) + "</mo>"
                                let open = "<mrow><mspace width=\"0.3em\"></mspace>"
                                let close = "<mspace width=\"0.3em\"></mspace></mrow>"
                                content = [.raw(carrier)]
                                if arrow.hasLower { content += [.raw(open), .node(children[1], Self.scriptStyle(style)), .raw(close)] }
                                content += [.raw(open), .node(children[0], Self.scriptStyle(style)), .raw(close)]
                                break
                            }
                            tag = arrow.hasLower ? "munderover" : "mover"
                            // The pinned builder tests charAt(0) on the backslash-prefixed label.
                            let carrier = "<mo stretchy=\"true\" minsize=\"3.0em\">"
                                + (try XMLWriter.escape(arrow.command.scalar)) + "</mo>"
                            elementCount += arrow.hasLower ? 3 : 2
                            guard elementCount <= notation.budgets.drawOperations else { throw CoreFailure.exhausted("Stretch-arrow element budget exhausted") }
                            content = [.raw(carrier)]
                            if arrow.hasLower {
                                content += [.raw("<mpadded width=\"+0.6em\" lspace=\"0.3em\">"), .node(children[1], Self.scriptStyle(style)), .raw("</mpadded>")]
                            }
                            content += [.raw("<mpadded width=\"+0.6em\" lspace=\"0.3em\">"), .node(children[0], Self.scriptStyle(style)), .raw("</mpadded>")]
                            break
                        }
                        if let space = node.spaceIntent {
                            guard authoringContext, let width = CoreAuthoringSpace.width(space, style: style) else {
                                throw CoreFailure.unsupported("Explicit spacing is not selected")
                            }
                            if space.unit == .mu {
                                tag = "mspace"; attributes += " width=\"" + width + "\" data-tex-mu=\"\(Int(space.value))\""
                            } else if style == .script || style == .scriptScript {
                                // E's frozen target puts semantic identity/origin on
                                // this outer wrapper once; only its empty inner space
                                // resets to text size. No neighboring subtree enters it.
                                tag = "mstyle"; attributes += " scriptlevel=\"0\" displaystyle=\"false\""
                                elementCount += 1
                                guard elementCount <= notation.budgets.drawOperations else { throw CoreFailure.exhausted("Core space wrapper budget exhausted") }
                                content = [.raw("<mspace width=\"" + width + "\"></mspace>")]
                            } else {
                                tag = "mspace"; attributes += " width=\"" + width + "\""
                            }
                            break
                        }
                        if operatorContext, let glue = node.glueIntent {
                            guard glue == .thin else { throw CoreFailure.unsupported("Only selected thin glue has a Core recipe") }
                            tag = "mspace"; attributes += " width=\"" + CoreMathList.width(forMu: 3) + "\" data-tex-mu=\"3\""
                            break
                        }
                        tag = fontContext && node.mathStyle != nil ? "mstyle" : "mrow"
                        content = symbolContext ? mathList(children, style: style, context: listContext,
                            forcedClass: transparent(node) ? effectiveClass : nil) : children.map { .node($0, style) }
                        if operatorContext, node.operatorIntent?.definition?.kind == .operatorNameBody {
                            elementCount += 1
                            guard elementCount <= notation.budgets.drawOperations else { throw CoreFailure.exhausted("Core function element budget exhausted") }
                            content.append(.raw("<mo lspace=\"0em\" rspace=\"0em\">&#x2061;</mo>"))
                        }
                    case .group(let body):
                        if case .accent(let command, _, _) = node.textIntent {
                            guard accentText, let scalar = UnicodeScalar(command.presentationScalar) else {
                                throw CoreFailure.unsupported("Text accent needs its exact selected source and logical mark")
                            }
                            elementCount += 1
                            guard elementCount <= notation.budgets.drawOperations else { throw CoreFailure.exhausted("Text accent element budget exhausted") }
                            tag = "mover"; attributes += " accent=\"true\""
                            content = [.node(body, style), .raw("<mo>" + (try XMLWriter.escape(String(scalar))) + "</mo>")]
                            break
                        }
                        if let decoration = node.decorationIntent {
                            if target == .presentationW23, CoreFeatureCarriers.isPresentationSegment(decoration.kind) {
                                guard featureContext else { throw CoreFailure.unsupported("W23 segment requires the exact feature context") }
                                tag = "mrow"
                                attributes += " class=\"rhoe-w23-segment\" data-decoration-kind=\"" + decoration.kind.rawValue
                                    + "\" data-placement=\"" + (decoration.kind.placement == .above ? "above" : "below") + "\""
                                elementCount += 3
                                guard elementCount <= notation.budgets.drawOperations else {
                                    throw CoreFailure.exhausted("W23 segment paint/nucleus wrapper element budget exhausted")
                                }
                                content = [.raw("<mrow class=\"rhoe-w23-segment-nucleus\">"), .node(body, style), .raw("</mrow>"),
                                    .raw("<mspace class=\"rhoe-w23-segment-caps\" width=\"0em\" aria-hidden=\"true\"></mspace>"),
                                    .raw("<mspace class=\"rhoe-w23-segment-shaft\" width=\"0em\" aria-hidden=\"true\"></mspace>")]
                            } else {
                                guard featureContext, let carrier = CoreFeatureCarriers.text(for: decoration.kind) else {
                                    throw CoreFailure.unsupported(supportsCompatibilityStretch
                                        ? "Decoration has no declared logical carrier in this finite Core policy"
                                        : "Decoration has no admitted primary logical carrier")
                                }
                                let above = decoration.kind.placement == .above
                                tag = above ? "mover" : "munder"
                                attributes += above ? " accent=\"true\"" : " accentunder=\"true\""
                                let stretchy = decoration.kind.recipe != .fixedAccent
                                elementCount += 1
                                guard elementCount <= notation.budgets.drawOperations else {
                                    throw CoreFailure.exhausted("Core decoration carrier element budget exhausted")
                                }
                                let carrierMarkup = "<mo form=\"postfix\" lspace=\"0em\" rspace=\"0em\" stretchy=\""
                                    + (stretchy ? "true" : "false") + "\" largeop=\"false\" movablelimits=\"false\">"
                                    + (try XMLWriter.escape(carrier)) + "</mo>"
                                content = [.node(body, style), .raw(carrierMarkup)]
                            }
                        } else if fontContext && (node.fontScope != nil || node.mathStyle != nil) {
                            tag = node.mathStyle != nil ? "mstyle" : "mrow"
                            content = mathList([body], style: style, context: node.atomClassOverride == nil ? listContext : nil,
                                forcedClass: transparent(node) ? effectiveClass : nil)
                        } else {
                            tag = "mrow"; attributes += " data-group=\"true\""; content = [.node(body, style)]
                        }
                    case .table(let rows, let intent):
                        guard tableContext else { throw CoreFailure.unsupported("Table is outside this Core contract") }
                        try TableContract.validate(rows: rows, intent: intent, budgets: notation.budgets)
                        tag = "mtable"
                        if coreV2 {
                            // Core table elements, fixed enum-derived alignment, and
                            // no legacy rowspacing or Presentation stylesheet.
                            let cellCount = rows.reduce(0) { $0 + $1.count }
                            elementCount += rows.count + 2 * cellCount
                            guard elementCount <= notation.budgets.drawOperations else { throw CoreFailure.exhausted("Core table wrapper element budget exhausted") }
                            content = []
                            for row in rows {
                                content.append(.raw("<mtr>"))
                                for (column, cell) in row.enumerated() {
                                    let cellStyle = intent.cellStyle
                                    let level = cellStyle == .script ? "1" : cellStyle == .scriptScript ? "2" : "0"
                                    let display = cellStyle == .display ? "true" : "false"
                                    let alignment = intent.columnAlignments[column]
                                    let cellAttributes = alignment == .center ? "" : " style=\"text-align:" + alignment.rawValue + "\""
                                    content += [.raw("<mtd" + cellAttributes + "><mstyle displaystyle=\"" + display + "\" scriptlevel=\"" + level + "\">"), .node(cell, cellStyle), .raw("</mstyle></mtd>")]
                                }
                                content.append(.raw("</mtr>"))
                            }
                            break
                        }
                        let gapPlan = presentationGaps[id]
                        if let stretch = intent.stretch, gapPlan == nil {
                            let addsJot = intent.isAlignment || intent.environment == .gathered || intent.environment == .gatherStar
                            let gap = 0.16 + stretch.value - 1 + (addsJot ? 0.09 : 0)
                            // Pinned units.makeEm rounds to four decimal places.
                            var token = String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), gap)
                            while token.last == "0" { token.removeLast() }
                            if token.last == "." { token.removeLast() }
                            if token == "-0" { token = "0" }
                            attributes += " rowspacing=\"" + (try XMLWriter.escape(token)) + "em\""
                        }
                        let rulePlan = presentationRules[id]
                        var tableClasses: [String] = []
                        if gapPlan != nil {
                            guard [.text, .display].contains(style) else {
                                throw CoreFailure.unsupported("W23 display-gap carrier requires a text/display parent; script parent is not silently rescaled")
                            }
                            tableClasses.append("rhoe-w23-gap-table")
                        }
                        if rulePlan != nil { tableClasses.append("rhoe-w26-rule-table") }
                        if !tableClasses.isEmpty { attributes += " class=\"" + tableClasses.joined(separator: " ") + "\"" }
                        if w26Presentation, let authoring = intent.authoring, !authoring.isEmpty {
                            let record = String(decoding: try InspectionEncoding.encode(authoring), as: UTF8.self)
                            attributes += " data-rhoe-table-authoring=\"" + (try XMLWriter.escape(record)) + "\""
                        }
                        if intent.environment.isDisplayEnvironment {
                            guard supportsCompatibilityDisplay, notation.draft.mode == .display, (intent.displayProvenance != nil || intent.standaloneTag == true) else {
                                throw CoreFailure.unsupported("Authored display table requires its exact logical Core context")
                            }
                            if intent.standaloneTag == true { attributes += " data-display-tag=\"standalone\"" }
                            else { attributes += " data-display-environment=\"" + (try XMLWriter.escape(intent.authoredEnvironmentName ?? intent.environment.rawValue)) + "\"" }
                            attributes += " data-display-source-mode=\"display\""
                            if let pairs = intent.alignmentPairs { attributes += " data-alignment-pairs=\"" + String(pairs) + "\"" }
                        }
                        // Model already bounds dimensions before flattening. Count every
                        // generated row/cell/style wrapper against the existing XML budget.
                        let cellCount = rows.reduce(0) { $0 + $1.count }
                        elementCount += rows.count + 2 * cellCount
                        guard elementCount <= notation.budgets.drawOperations else {
                            throw CoreFailure.exhausted("Core table wrapper element budget exhausted")
                        }
                        let cellStyle = intent.cellStyle
                        let level = cellStyle == .script ? "1" : (cellStyle == .scriptScript ? "2" : "0")
                        let styleOpen = "<mstyle displaystyle=\"" + (cellStyle == .display ? "true" : "false")
                            + "\" scriptlevel=\"" + level + "\">"
                        content = []
                        for (rowIndex, row) in rows.enumerated() {
                            let gap = gapPlan?.rows[rowIndex]
                            var rowAttributes = ""
                            if let distance = gap?.distance {
                                let origin = String(decoding: try InspectionEncoding.encode(distance.origin), as: UTF8.self)
                                rowAttributes = " data-row-distance-origin=\"" + (try XMLWriter.escape(origin)) + "\""
                            }
                            content.append(.raw("<mtr" + rowAttributes + ">"))
                            let label = intent.rowTags.first(where: { $0.row == rowIndex })
                            if intent.tagsOnLeft == true {
                                elementCount += 1
                                guard elementCount <= notation.budgets.drawOperations else { throw CoreFailure.exhausted("Equation tag output budget") }
                                content.append(.raw("<mtd class=\"rhoe-equation-tag\" style=\"text-align:right;padding-right:1em\">"))
                                if let label { content.append(.node(label.label, .text)) }
                                content.append(.raw("</mtd>"))
                            }
                            for (column, cell) in row.enumerated() {
                                let alignment = intent.columnAlignments[column].rawValue
                                let ruleAttributes = rulePlan?.attributes(row: rowIndex, column: column) ?? ""
                                content.append(.raw("<mtd style=\"text-align:" + alignment + "\"" + ruleAttributes + ">"))
                                if let gap {
                                    elementCount += 3
                                    guard elementCount <= notation.budgets.drawOperations else {
                                        throw CoreFailure.exhausted("W23 display-gap cell wrapper element budget exhausted")
                                    }
                                    content.append(.raw("<mpadded depth=\"" + gap.depthAdjustment + "\"><mrow><mspace width=\"0em\" height=\"" + gap.strutHeight + "\" depth=\""
                                        + gap.strutDepth + "\"></mspace>"))
                                }
                                content.append(.raw(styleOpen))
                                // A cell is a real independent math list; no inherited
                                // outer-list context or previous cell class is reused.
                                content.append(.node(cell, cellStyle))
                                content.append(.raw("</mstyle>"))
                                if gap != nil { content.append(.raw("</mrow></mpadded>")) }
                                content.append(.raw("</mtd>"))
                            }
                            if intent.tagsOnLeft != true, let label {
                                elementCount += 1
                                guard elementCount <= notation.budgets.drawOperations else { throw CoreFailure.exhausted("Equation tag output budget") }
                                content.append(.raw("<mtd class=\"rhoe-equation-tag\" style=\"text-align:right;padding-left:1em\">"))
                                content.append(.node(label.label, .text))
                                content.append(.raw("</mtd>"))
                            }
                            content.append(.raw("</mtr>"))
                        }
                    case .fraction(let numerator, let denominator, let fractionStyle, let bar):
                        let effective: MathStyle
                        var styleAttributes = ""
                        if supportsCompatibilityStretch, let sourceFraction = node.generalizedFractionIntent {
                            switch sourceFraction.style {
                            case .inherited: effective = style
                            case .display: effective = .display; styleAttributes = " displaystyle=\"true\" scriptlevel=\"0\""
                            case .text: effective = .text; styleAttributes = " displaystyle=\"false\" scriptlevel=\"0\""
                            case .script: effective = .script; styleAttributes = " displaystyle=\"false\" scriptlevel=\"1\""
                            case .scriptScript: effective = .scriptScript; styleAttributes = " displaystyle=\"false\" scriptlevel=\"2\""
                            }
                            attributes += " data-fraction-command=\"" + (try XMLWriter.escape(sourceFraction.command.command)) + "\""
                            attributes += " data-fraction-style=\"" + sourceFraction.style.rawValue + "\""
                            let thicknessKind: String
                            switch sourceFraction.thickness {
                            case .defaultRule: thicknessKind = "default"
                            case .none: thicknessKind = "none"
                            case .explicit: thicknessKind = "explicit"
                            }
                            attributes += " data-fraction-thickness=\"" + thicknessKind + "\""
                        } else {
                            switch fractionStyle {
                            case .inherited: effective = style
                            case .display: effective = .display; styleAttributes = " displaystyle=\"true\" scriptlevel=\"0\""
                            case .text: effective = .text; styleAttributes = " displaystyle=\"false\" scriptlevel=\"0\""
                            }
                        }
                        var fractionAttributes = styleAttributes
                        if !bar { fractionAttributes += " linethickness=\"0\"" }
                        else if supportsCompatibilityStretch, let fraction = node.generalizedFractionIntent,
                                case .explicit(let length) = fraction.thickness {
                            let value: String
                            if target == .convergenceW19 || target == .presentationW23 || coreV2 {
                                guard let origin = fraction.thicknessOrigin, !origin.spans.isEmpty,
                                      fraction.provenance != nil || fraction.macroProvenance != nil else {
                                    throw CoreFailure.unsupported("W19 fraction conversion requires its original numeric owner/provenance")
                                }
                                do {
                                    let converted = try CoreConvergenceLength.serialize(length, style: effective)
                                    value = converted.token
                                    if converted.rounded {
                                        guard origin.spans.count <= notation.budgets.tokens - roundedLengthSpans.count else {
                                            throw CoreFailure.exhausted("W19 rational diagnostic origin budget exhausted")
                                        }
                                        roundedLengthSpans += origin.spans
                                    }
                                } catch let error as CoreConvergenceLength.Failure {
                                    throw CoreFailure.unsupported(error.message)
                                }
                            } else {
                                // Frozen candidate2025 policy and formatter.
                                guard [.em, .ex, .pt, .mm, .cm, .in, .px, .pc].contains(length.unit) else {
                                    throw CoreFailure.unsupported("Positive fraction thickness unit has no reviewed logical Core serialization")
                                }
                                value = String(format: "%.12g", locale: Locale(identifier: "en_US_POSIX"), length.value) + length.unit.rawValue
                            }
                            fractionAttributes += " linethickness=\"" + value + "\""
                        }
                        let childStyle: MathStyle = effective == .display ? .text : Self.scriptStyle(effective)
                        if let fraction = node.generalizedFractionIntent,
                           fraction.leftDelimiterID != nil || fraction.rightDelimiterID != nil {
                            if supportsCompatibilityStretch {
                                let left = fraction.leftDelimiterID.flatMap { OperatorDelimiterContract.delimiterDefinition(id: $0)?.logicalText }
                                let right = fraction.rightDelimiterID.flatMap { OperatorDelimiterContract.delimiterDefinition(id: $0)?.logicalText }
                                guard fraction.leftDelimiterID == nil || left != nil,
                                      fraction.rightDelimiterID == nil || right != nil else {
                                    throw CoreFailure.unsupported("Fraction logical delimiter is outside the declared inventory")
                                }
                                tag = "mrow"
                                let forced = !styleAttributes.isEmpty
                                elementCount += 1 + (left == nil ? 0 : 1) + (right == nil ? 0 : 1) + (forced ? 1 : 0)
                                guard elementCount <= notation.budgets.drawOperations else {
                                    throw CoreFailure.exhausted("Core generalized fraction wrapper budget exhausted")
                                }
                                let fence = " fence=\"true\" stretchy=\"true\" symmetric=\"true\" lspace=\"0em\" rspace=\"0em\""
                                content = []
                                if forced { content.append(.raw("<mstyle" + styleAttributes + ">")) }
                                if let left { content.append(.raw("<mo form=\"prefix\"" + fence + ">" + (try XMLWriter.escape(left)) + "</mo>")) }
                                content += [.raw("<mfrac" + fractionAttributes + ">"), .node(numerator, childStyle), .node(denominator, childStyle), .raw("</mfrac>")]
                                if let right { content.append(.raw("<mo form=\"postfix\"" + fence + ">" + (try XMLWriter.escape(right)) + "</mo>")) }
                                if forced { content.append(.raw("</mstyle>")) }
                            } else {
                              guard featureContext, fraction.command.isPrimary,
                                  fraction.leftDelimiterID == "(", fraction.rightDelimiterID == ")", !bar else {
                                throw CoreFailure.unsupported("Fraction fences are outside the primary parenthesis target")
                              }
                              tag = "mrow" // Historical primary policy/wire stays frozen.
                              elementCount += 3
                              guard elementCount <= notation.budgets.drawOperations else {
                                throw CoreFailure.exhausted("Core fraction fence element budget exhausted")
                              }
                              let fence = " fence=\"true\" stretchy=\"true\" symmetric=\"true\" lspace=\"0em\" rspace=\"0em\""
                              content = [.raw("<mo form=\"prefix\"" + fence + ">(</mo><mfrac" + fractionAttributes + ">"),
                                       .node(numerator, childStyle), .node(denominator, childStyle),
                                       .raw("</mfrac><mo form=\"postfix\"" + fence + ">)</mo>")]
                            }
                        } else {
                            tag = "mfrac"; attributes += fractionAttributes
                            content = [.node(numerator, childStyle), .node(denominator, childStyle)]
                        }
                    case .radical(let body, let index):
                        if let index { tag = "mroot"; content = [.node(body, style), .node(index, .scriptScript)] }
                        else { tag = "msqrt"; content = [.node(body, style)] }
                    case .largeOperator(let symbolID, let text, let limits):
                        if operatorContext, let intent = node.operatorIntent, let definition = intent.definition {
                            guard definition.id == symbolID, definition.logicalText.utf8.elementsEqual(text.utf8),
                                  limits == (definition.defaultLimits ? .display : .never) else {
                                throw CoreFailure.unsupported("Operator semantic identity differs from its finite definition")
                            }
                            if definition.kind == .builtInName {
                                elementCount += 2
                                guard elementCount <= notation.budgets.drawOperations else {
                                    throw CoreFailure.exhausted("Core function element budget exhausted")
                                }
                                // Function label plus invisible application operator
                                // is one rooted script base. No visible parentheses.
                                tag = "mrow"
                                let labelText = try Self.presentationBuiltinLabel(text, bold: operatorAlphabets[id] == .boldSymbol)
                                content = [.raw("<mi mathvariant=\"normal\">" + (try XMLWriter.escape(labelText))
                                    + "</mi><mo lspace=\"0em\" rspace=\"0em\">&#x2061;</mo>")]
                            } else {
                                tag = "mo"; attributes += " largeop=\"" + (definition.growsInDisplay ? "true" : "false")
                                    + "\" movablelimits=\"false\" lspace=\"0em\" rspace=\"0em\""
                                content = [.raw(try XMLWriter.escape(text))]
                            }
                            break
                        }
                        guard let declaration = registry.manifest.symbols.first(where: { $0.id == symbolID }),
                              declaration.text == text, declaration.limits == limits else {
                            throw CoreFailure.unsupported("Large operator identity/limits differ from the admitted registry")
                        }
                        tag = "mo"; attributes += " largeop=\"true\" movablelimits=\"false\""
                        if symbolContext { attributes += " lspace=\"0em\" rspace=\"0em\"" }
                        content = [.raw(try XMLWriter.escape(text))]
                    case .scripts(let base, let lower, let upper, let placement):
                        if featureContext, let decoration = nodes[base]?.decorationIntent, decoration.kind.recipe == .brace {
                            let matchingOnly = decoration.kind.placement == .above ? upper != nil && lower == nil : lower != nil && upper == nil
                            let oppositeOnly = decoration.kind.placement == .above ? lower != nil && upper == nil : upper != nil && lower == nil
                            guard (placement == .limits && matchingOnly) || (placement == .side && oppositeOnly) else {
                                throw CoreFailure.unsupported("Mixed brace scripts require distinct nested label and side owners")
                            }
                        }
                        let limits: Bool
                        switch placement {
                        case .side: limits = false
                        case .limits: limits = true
                        case .operatorDefault:
                            if operatorContext, let intent = nodes[base]?.operatorIntent {
                                limits = intent.usesLimits(in: style)
                                break
                            }
                            guard case .largeOperator(_, _, let policy) = nodes[base]?.kind else {
                                throw CoreFailure.unsupported("operatorDefault attachment requires a direct large operator")
                            }
                            limits = policy == .always || (policy == .display && style == .display)
                        }
                        switch (lower != nil, upper != nil, limits) {
                        case (true, true, true): tag = "munderover"
                        case (true, false, true): tag = "munder"
                        case (false, true, true): tag = "mover"
                        case (true, true, false): tag = "msubsup"
                        case (true, false, false): tag = "msub"
                        case (false, true, false): tag = "msup"
                        default: throw CoreFailure.unsupported("Empty script attachment")
                        }
                        if limits {
                            if lower != nil { attributes += " accentunder=\"false\"" }
                            if upper != nil { attributes += " accent=\"false\"" }
                        }
                        content = [.node(base, style, effectiveClass: effectiveClass)]
                        if let lower { content.append(.node(lower, Self.scriptStyle(style))) }
                        if let upper { content.append(.node(upper, Self.scriptStyle(style))) }
                    }
                    try writer.append("<" + tag + attributes + ">")
                    events.append(.raw("</" + tag + ">"))
                    events.append(contentsOf: content.reversed())
                }
            }
            let structuralNote = target == .presentationW23
                ? (w26Presentation
                    ? "Presentation MathML requires its exact W26 stylesheet; single solid/dashed table rules and original authoring records are logical CSS carriers. Repeated rules and undeclared row-distance/frame policies remain unsupported; native geometry and browser/KaTeX pixel equivalence are unverified."
                    : w25Presentation
                    ? "Presentation MathML requires its exact W25 stylesheet; logical fixed-fence correction and custom capped-segment/authored-gap carriers do not certify strict Core, accessibility, native geometry or browser/KaTeX pixel equivalence."
                    : "Presentation MathML requires the exact bundled W23 CSS; custom capped-segment and authored-gap carriers are not strict Core, certified accessibility, native geometry or browser/KaTeX pixel equivalence.")
                : tableContext
                ? (coreV2 ? "Standalone Core export uses fixed inline CSS for text and cell alignment where needed; no companion stylesheet or exact-font closure is certified." : "Direct structural Core export with finite generated table-cell alignment when present; no external stylesheet or exact-font closure is certified.")
                : "Direct structural Core export; no CSS recipe or exact-font closure is required or certified. Browser metrics and KaTeX pixel equivalence are unverified."
            var notes: [Diagnostic] = [
                    .init(code: .fidelityLoss, severity: .note, backend: .core, sourceProfile: source.profile,
                        message: structuralNote)
                ]
            if !rawOwners.isEmpty {
                var spans: [SourceSpan] = []
                for id in rawOwners {
                    guard let record = nodes[id]?.rawDataAnnotation else { throw CoreFailure.unsupported("Missing raw diagnostic owner") }
                    guard 3 <= notation.budgets.tokens - spans.count else { throw CoreFailure.exhausted("Raw diagnostic span budget exhausted") }
                    spans += [record.invocation, record.rawArgument, record.rawContent]
                }
                notes.append(.init(code: .fidelityLoss, severity: .note, backend: .core, sourceProfile: source.profile,
                    featureID: "presentation-raw-data-literal", spans: spans,
                    message: "Literal raw data is retained as inert public-DTO JSON; no source HTML attributes, CSS or URLs are applied. Browser/native behavior and accessibility are not certified."))
            }
            if target == .presentationW23 {
                var spans: [SourceSpan] = []
                for node in notation.draft.nodes {
                    for origin in presentationGaps[node.id]?.roundedOrigins ?? [] {
                        guard origin.spans.count <= notation.budgets.tokens - spans.count else {
                            throw CoreFailure.exhausted("W23 gap rounding origin budget exhausted")
                        }
                        spans += origin.spans
                    }
                }
                if !spans.isEmpty {
                    notes.append(.init(code: .fidelityLoss, severity: .warning, backend: .core, sourceProfile: source.profile,
                        featureID: "presentation-w23-gap-rounding", spans: spans,
                        message: "W23 authored gap values are rounded half-even to eighteen decimal em places; exact source values and owners remain retained."))
                }
            }
            if !roundedLengthSpans.isEmpty {
                notes.append(.init(code: .fidelityLoss, severity: .warning, backend: .core, sourceProfile: source.profile,
                    featureID: "core-convergence-rational", spans: roundedLengthSpans,
                    message: (coreV2 ? "Core successor" : "W19") + " logical rational fraction lengths are rounded half-even to eighteen decimal em places; physical/browser equivalence is unverified."))
            }
            if tableContext, notation.draft.nodes.contains(where: { if case .table = $0.kind { true } else { false } }) {
                notes.append(.init(code: .fidelityLoss, severity: .warning, backend: .core, sourceProfile: source.profile,
                    featureID: "core-tables", message: "Logical table rows, cell styles and finite text alignment are exported; browser spacing, native geometry and accessibility are unverified."))
            }
            if supportsCompatibilityDisplay {
                var displaySpans: [SourceSpan] = []
                for node in notation.draft.nodes {
                    guard case .table(_, let intent) = node.kind, intent.environment.isDisplayEnvironment else { continue }
                    guard node.origin.spans.count <= notation.budgets.tokens - displaySpans.count else {
                        throw CoreFailure.exhausted("Core display diagnostic origin budget exhausted")
                    }
                    displaySpans += node.origin.spans
                }
                if !displaySpans.isEmpty {
                    notes.append(.init(code: .fidelityLoss, severity: .warning, backend: .core, sourceProfile: source.profile,
                        featureID: "core-display-environments", spans: displaySpans,
                        message: "Authored unnumbered display environment, mode, rows and pair counts remain logical; native/browser spacing, tags/numbering, physical metrics and accessibility are not certified."))
                }
            }
            if authoringContext, notation.draft.nodes.contains(where: { $0.spaceIntent != nil }) {
                notes.append(.init(code: .fidelityLoss, severity: .warning, backend: .core, sourceProfile: source.profile,
                    featureID: "core-authoring-spaces", message: "Explicit logical units/styles are exported; target font metrics and browser geometry are unverified."))
            }
            let featureNodes = featureContext ? notation.draft.nodes.filter { $0.decorationIntent != nil || $0.generalizedFractionIntent != nil } : []
            if !featureNodes.isEmpty {
                var featureSpans: [SourceSpan] = []
                for node in featureNodes {
                    current = node
                    guard node.origin.spans.count <= notation.budgets.tokens - featureSpans.count else {
                        throw CoreFailure.exhausted("Core feature diagnostic source-span budget exhausted")
                    }
                    featureSpans.append(contentsOf: node.origin.spans)
                }
                notes.append(.init(code: .fidelityLoss, severity: .warning, backend: .core, sourceProfile: source.profile,
                    featureID: "core-features", spans: featureSpans,
                    message: (target == .presentationW23 ? outputProducer : target == .convergenceW19 ? Self.convergenceRevision
                        : registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessV2Identity) ? Self.featureDisplayV2TargetRevision
                        : registry.identity == (try? RegistrySnapshot.featuresStretchDotlessV2Identity) ? Self.featureStretchV2TargetRevision
                        : supportsCompatibilityDisplay ? Self.featureDisplayTargetRevision
                        : supportsCompatibilityStretch ? Self.featureStretchTargetRevision : Self.featureTargetRevision)
                        + " exports logical decorations, labels and fraction styles/fences; target fonts, stretch shape, skew/attachment, native/physical geometry, accessibility and browser rendering remain unverified."))
                if supportsCompatibilityStretch, featureNodes.contains(where: { $0.generalizedFractionIntent?.isContinued == true }) {
                    notes.append(.init(code: .fidelityLoss, severity: .warning, backend: .core, sourceProfile: source.profile,
                        featureID: "core-continued-fraction-strut", spans: featureSpans,
                        message: "cfrac remains a distinct display fraction; its pinned numerator strut is not encoded as native geometry in logical Core."))
                }
            }
            let css = target == .presentationW23
                ? (w26Presentation ? CoreFeatureCarriers.presentationW26CSS
                    : w25Presentation ? CoreFeatureCarriers.presentationW25CSS
                    : supportsW24Source ? CoreFeatureCarriers.presentationW24CSS : CoreFeatureCarriers.presentationCSS) : ""
            return .exported(.init(notation: notation, coreSnapshot: target, markup: writer.text, css: css,
                stylesheetRevision: outputProducer, resourceDependencies: [], diagnostics: notes))
        } catch CoreFailure.unsupported(let message) {
            return .unsupported([diagnostic(.unsupportedFeature, message, node: current)])
        } catch CoreFailure.exhausted(let message) {
            return .failed([diagnostic(.resourceExhausted, message, node: current)])
        }
    }

    /// Selected builtin function names contain only Latin letters. Encode their
    /// mathematical bold meaning directly; normal mi disables automatic italic.
    /// This never resolves a font or changes the original operator/source tree.
    private static func presentationBuiltinLabel(_ text: String, bold: Bool) throws -> String {
        guard bold else { return text }
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            let value: UInt32
            switch scalar.value {
            case 0x41...0x5a: value = 0x1d400 + scalar.value - 0x41
            case 0x61...0x7a: value = 0x1d41a + scalar.value - 0x61
            default: throw CoreFailure.unsupported("Builtin label has no selected logical mathematical-bold letter recipe")
            }
            guard let logical = UnicodeScalar(value) else { throw CoreFailure.unsupported("Invalid logical builtin label scalar") }
            result.append(logical)
        }
        return String(result)
    }

    /// One bounded pass over the original validated tree. No ancestor searches,
    /// source parsing or changes to old context label recipes.
    private static func presentationOperatorAlphabets(_ document: ValidatedNotationDocument) throws -> [NodeID: MathAlphabet] {
        let nodes = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
        var pending: [(NodeID, MathAlphabet?)] = [(document.draft.root, nil)]
        var result: [NodeID: MathAlphabet] = [:]
        var remaining = document.draft.nodes.count
        while let (id, inherited) = pending.popLast() {
            guard remaining > 0, let node = nodes[id] else {
                throw CoreFailure.unsupported("Presentation operator scope differs from the validated tree")
            }
            remaining -= 1
            let alphabet = node.fontScope ?? inherited
            if node.operatorIntent?.definition?.kind == .builtInName, let alphabet { result[id] = alphabet }
            // Source/Model tables reset the inherited alphabet at every cell.
            // Explicit inner scopes still override this boundary independently.
            let childAlphabet: MathAlphabet?
            if case .table = node.kind { childAlphabet = nil } else { childAlphabet = alphabet }
            for child in node.kind.children.reversed() { pending.append((child, childAlphabet)) }
        }
        guard remaining == 0 else { throw CoreFailure.unsupported("Presentation operator scope left detached nodes") }
        return result
    }

    private static func sameBytes(_ lhs: String?, _ rhs: String?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): true
        case (.some(let a), .some(let b)): a.utf8.elementsEqual(b.utf8)
        default: false
        }
    }

    private static func scriptStyle(_ style: MathStyle) -> MathStyle {
        style == .display || style == .text ? .script : .scriptScript
    }
}

private enum CoreEvent {
    case node(NodeID, MathStyle, effectiveClass: AtomClass? = nil, listContext: CoreListContext? = nil)
    case rawDataAnnotation(NodeID)
    case raw(String), space(Int)
}
private struct CoreListContext {
    let classes: [NodeID: AtomClass]
    let spaces: [NodeID: Int]
}
private enum CoreFailure: Error { case unsupported(String), exhausted(String) }

private struct XMLWriter {
    let maximum: Int
    var text = ""
    var count = 0
    mutating func append(_ fragment: String) throws {
        let size = fragment.utf8.count
        guard size <= maximum - count else { throw CoreFailure.exhausted("Core markup byte safety ceiling exhausted") }
        text.append(fragment); count += size
    }
    // One path for text, inert source/provenance annotations and attribute values.
    // Numeric whitespace references preserve exact source through XML attribute parsing.
    static func escape(_ value: String) throws -> String {
        var result = XMLWriter(maximum: CoreExporter.maximumMarkupBytes)
        for scalar in value.unicodeScalars {
            let escaped: String
            switch scalar.value {
            case 38: escaped = "&amp;"
            case 60: escaped = "&lt;"
            case 62: escaped = "&gt;"
            case 34: escaped = "&quot;"
            case 39: escaped = "&apos;"
            case 9: escaped = "&#9;"
            case 10: escaped = "&#10;"
            case 13: escaped = "&#13;"
            case 0..<32, 0xfffe, 0xffff: throw CoreFailure.unsupported("Source/notation contains a scalar forbidden by XML 1.0")
            default: escaped = String(scalar)
            }
            try result.append(escaped)
        }
        return result.text
    }
}
