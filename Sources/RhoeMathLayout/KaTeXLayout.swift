import RhoeMathModel
import RhoeMathFontData

/// Bounded compatibility geometry from validated notation and immutable prepared data.
/// No source parsing, native font lookup, UI measurement or browser dependency.
public struct KaTeXLayout: MathLayingOut, TextKaTeXLayingOut, TextKaTeXStyledLayingOut, TextKaTeXUnicodeLayingOut, TextKaTeXAccentLayingOut {
    public static let revision = "W01.C.katex-layout.v2"
    public static let w24Revision = "W24.C.katex-layout.everyday.v1"
    public static let w23Revision = "W23.C.katex-layout.common.v1"
    public static let w23RawDataRevision = "W23.C.katex-layout.raw-data-literal.v1"
    public static let greekRevision = "W07.C.katex-layout.v3"
    public static let symbolsRevision = "W08.C.katex-layout.v5"
    public static let fontStylesRevision = "W09.C.katex-layout.v6"
    public static let operatorDelimiterRevision = "W10.C.katex-layout.v7"
    public static let scopedBuiltinNameRevision = "W10.C.katex-layout.v8"
    public static let classlessMiddleRevision = "W12.C.katex-layout.v9"
    public static let tableRevision = "W13.C.katex-layout.tables.v1"
    public static let tableStretchRevision = "W13.C.katex-layout.tables.v2"
    public static let authoringRevision = "W14.C.katex-layout.authoring.v2"
    public static let authoringStretchRevision = "W14.C.katex-layout.authoring-stretch.v2"
    public static let featuresRevision = "W16.C.katex-layout.features.v1"
    public static let featuresDotlessRevision = "W16.C.katex-layout.features-dotless.v1"
    public static let featuresStretchDotlessRevision = "W18.C.katex-layout.features-stretch-dotless.v1"
    public static let featuresStretchDotlessV2Revision = "W18.C.katex-layout.features-stretch-dotless.v2"
    public static let featuresDisplayDotlessRevision = "W18.C.katex-layout.features-display-dotless.v1"
    public static let featuresDisplayDotlessV2Revision = "W18.C.katex-layout.features-display-dotless.v2"
    public static let emptyFractionsRevision = "W20.C.katex-layout.empty-fractions.v2"
    public let metrics: PreparedKaTeXMetrics
    public var producerRevision: String {
        metrics.context == .w24EverydaySource ? Self.w24Revision : metrics.context == .w23RawDataLiteral ? Self.w23RawDataRevision : metrics.context == .w23CommonSource ? Self.w23Revision : metrics.context == .featuresEmptyFractions ? Self.emptyFractionsRevision : metrics.context == .featuresConvergenceDotless ? "W19.E.katex-layout.convergence.v1" : metrics.context == .featuresDisplayDotlessV2 ? Self.featuresDisplayDotlessV2Revision : metrics.context == .featuresStretchDotlessV2 ? Self.featuresStretchDotlessV2Revision : metrics.context.usesCompatibilityDisplayContract ? Self.featuresDisplayDotlessRevision : metrics.context.usesCompatibilityStretchContract ? Self.featuresStretchDotlessRevision : metrics.context.usesFeatureDotlessContract ? Self.featuresDotlessRevision : metrics.context.usesFeatureContract ? Self.featuresRevision : metrics.context.usesAuthoringStretchContract ? Self.authoringStretchRevision : metrics.context.usesAuthoringContract ? Self.authoringRevision : metrics.context.usesTableStretchContract ? Self.tableStretchRevision : metrics.context.usesTableContract ? Self.tableRevision : metrics.context.usesClasslessMiddlePolicy ? Self.classlessMiddleRevision : metrics.context.usesScopedBuiltinNameCorrection ? Self.scopedBuiltinNameRevision : metrics.context.usesOperatorDelimiterContract ? Self.operatorDelimiterRevision : metrics.context.usesFontStyleContract ? Self.fontStylesRevision : metrics.context.usesSymbolContract ? Self.symbolsRevision :
            (metrics.context == .legacy ? Self.revision : Self.greekRevision)
    }
    public init(metrics: PreparedKaTeXMetrics) { self.metrics = metrics }

    public func layout(_ request: LayoutRequest) throws -> NativeOutcome {
        try layoutInternal(request, textSpace: nil)
    }

    /// Explicit finite source-to-layout route. The legacy layout method remains closed to macro notation.
    public func layoutMacro(_ compilation: AuthenticatedMacroCompilation, nominalSize: DrawingPoints,
                            resources: FontClosure, overflow: OverflowPolicy = .unbounded) throws -> NativeOutcome {
        let request = try LayoutRequest(notation: compilation.notation, profile: compilation.request.selection.kaTeXProfile,
                                        nominalSize: nominalSize, resources: resources, overflow: overflow)
        return try layoutInternal(request, textSpace: nil, authenticatedMacro: true)
    }

    /// Bounded combined source route with the same prepared KaTeX text faces.
    public func layoutSharedMacro(_ compilation: AuthenticatedMacroCompilation, spaces: PreparedStyledTextSpaces,
                                  nominalSize: DrawingPoints, overflow: OverflowPolicy = .unbounded,
                                  equationWidth: DrawingPoints? = nil) throws -> NativeOutcome {
        guard (compilation.request.selection == .sharedV1 || compilation.request.selection == .sharedV2 || compilation.request.selection == .sharedV3 || compilation.request.selection == .sharedV4 || compilation.request.selection == .sharedV5 || compilation.request.selection == .sharedV6 || compilation.request.selection == .sharedV7 || compilation.request.selection == .sharedV8 || (compilation.request.selection == .sharedV9 || (compilation.request.selection == .sharedV10 || (compilation.request.selection == .sharedV11 || (compilation.request.selection == .sharedV12 || (compilation.request.selection == .sharedV13 || (compilation.request.selection == .sharedV14 || compilation.request.selection == .sharedV15))))))), metrics.context == .w24EverydaySource,
              spaces.resources == metrics.closure, spaces.unicodeSelection,
              spaces.sharedV8Accents == (compilation.request.selection == .sharedV8),
              spaces.sharedV9Accents == (compilation.request.selection == .sharedV9 || (compilation.request.selection == .sharedV10 || (compilation.request.selection == .sharedV11 || (compilation.request.selection == .sharedV12 || (compilation.request.selection == .sharedV13 || (compilation.request.selection == .sharedV14 || compilation.request.selection == .sharedV15)))))),
              spaces.sharedV11Dotless == ((compilation.request.selection == .sharedV11 || (compilation.request.selection == .sharedV12 || (compilation.request.selection == .sharedV13 || (compilation.request.selection == .sharedV14 || compilation.request.selection == .sharedV15))))),
              spaces.sharedV12Accents == ((compilation.request.selection == .sharedV12 || (compilation.request.selection == .sharedV13 || (compilation.request.selection == .sharedV14 || compilation.request.selection == .sharedV15)))),
              let mainSpace = spaces.space(for: KaTeXFace.main.fontID) else {
            return .unsupported([diagnostic(.resourceMismatch, "Shared macro text requires its exact prepared KaTeX closure", sourceProfile: .katex0191)])
        }
        let request = try LayoutRequest(notation: compilation.notation, profile: compilation.request.selection.kaTeXProfile,
                                        nominalSize: nominalSize, resources: spaces.resources, overflow: overflow, equationWidth: equationWidth)
        return try layoutInternal(request, textSpace: mainSpace, styledSpaces: spaces, unicodeText: true, authenticatedMacro: true)
    }

    public func layoutTextKaTeX(_ request: TextKaTeXLayoutRequest) throws -> NativeOutcome {
        guard metrics.context == .w24EverydaySource, request.space.resources == metrics.closure,
              request.space.font == KaTeXFace.main.fontID else {
            return .unsupported([diagnostic(.resourceMismatch, "Text layout requires its exact pinned Main-Regular closure", sourceProfile: .katex0191TextV1)])
        }
        for node in request.compilation.notation.draft.nodes {
            if case .scope(let command, _, _, _) = node.textIntent, command != .text {
                return .unsupported([diagnostic(.unsupportedFeature, "Styled text faces are not selected for this native slice", sourceProfile: .katex0191TextV1)])
            }
        }
        let underlying = try LayoutRequest(notation: request.compilation.notation, profile: .rhoeTeXW24,
            nominalSize: request.nominalSize, resources: request.space.resources, overflow: request.overflow)
        return try layoutInternal(underlying, textSpace: request.space)
    }

    public func layoutStyledTextKaTeX(_ request: TextKaTeXStyledRequest) throws -> NativeOutcome {
        guard metrics.context == .w24EverydaySource, !request.spaces.unicodeSelection, request.spaces.resources == metrics.closure,
              let mainSpace = request.spaces.space(for: KaTeXFace.main.fontID) else {
            return .unsupported([diagnostic(.resourceMismatch, "Styled text requires the exact prepared W24 font closure", sourceProfile: .katex0191TextV1)])
        }
        let underlying = try LayoutRequest(notation: request.compilation.notation, profile: .rhoeTeXW24,
            nominalSize: request.nominalSize, resources: request.spaces.resources, overflow: request.overflow)
        return try layoutInternal(underlying, textSpace: mainSpace, styledSpaces: request.spaces)
    }

    public func layoutUnicodeTextKaTeX(_ request: TextKaTeXStyledRequest) throws -> NativeOutcome {
        guard metrics.context == .w24EverydaySource, request.spaces.unicodeSelection,
              request.compilation.request.selection == .inlineTextV2, request.spaces.resources == metrics.closure,
              let mainSpace = request.spaces.space(for: KaTeXFace.main.fontID) else {
            return .unsupported([diagnostic(.resourceMismatch, "Unicode text requires its exact prepared selection", sourceProfile: .katex0191TextV2)])
        }
        let underlying = try LayoutRequest(notation: request.compilation.notation, profile: .rhoeTeXW24,
            nominalSize: request.nominalSize, resources: request.spaces.resources, overflow: request.overflow)
        return try layoutInternal(underlying, textSpace: mainSpace, styledSpaces: request.spaces, unicodeText: true)
    }

    public func layoutAccentTextKaTeX(_ request: TextKaTeXStyledRequest) throws -> NativeOutcome {
        guard metrics.context == .w24EverydaySource, request.spaces.unicodeSelection,
              request.compilation.request.selection == .inlineTextV3, request.spaces.resources == metrics.closure,
              let mainSpace = request.spaces.space(for: KaTeXFace.main.fontID) else {
            return .unsupported([diagnostic(.resourceMismatch, "Text accents require their exact V3 source and prepared closure", sourceProfile: .katex0191TextV3)])
        }
        let underlying = try LayoutRequest(notation: request.compilation.notation, profile: .rhoeTeXW24,
            nominalSize: request.nominalSize, resources: request.spaces.resources, overflow: request.overflow)
        return try layoutInternal(underlying, textSpace: mainSpace, styledSpaces: request.spaces, unicodeText: true, accentText: true)
    }

    private func layoutInternal(_ request: LayoutRequest, textSpace: PreparedTextSpace?,
                                styledSpaces: PreparedStyledTextSpaces? = nil, unicodeText: Bool = false, accentText: Bool = false, authenticatedMacro: Bool = false) throws -> NativeOutcome {
        if let rejection = try validateLayoutRequest(request, textSpace: textSpace, unicodeText: unicodeText,
                                                     accentText: accentText, authenticatedMacro: authenticatedMacro) {
            return rejection
        }
        func diagnostic(_ code: Diagnostic.Code, _ message: String, spans: [SourceSpan] = []) -> Diagnostic {
            self.diagnostic(code,message,spans:spans,sourceProfile:metrics.context == .w23CommonSource || metrics.context == .w23RawDataLiteral || metrics.context == .w24EverydaySource
                ? request.notation.draft.sources.primary.profile : .katex019)
        }
        do {
            return .laidOut(try Worker(request: request, metrics: metrics, textSpace: textSpace, styledSpaces: styledSpaces, unicodeText: unicodeText, accentText: accentText, authenticatedMacro: authenticatedMacro).run())
        } catch let failure as EmptyFractionGeometry.Failure {
            guard metrics.context.usesEmptyFractionPolicy else { throw failure }
            return .failed([diagnostic(failure.code, failure.message, spans: failure.spans)])
        } catch let failure as Unsupported {
            return .unsupported([diagnostic(.unsupportedFeature, failure.message, spans: failure.spans)])
        } catch ContractError.limitExceeded(let message) {
            return .failed([diagnostic(.resourceExhausted, message)])
        } catch ContractError.invalid(let message) {
            guard metrics.context.usesEmptyFractionPolicy else { throw ContractError.invalid(message) }
            return .failed([diagnostic(.invalidNotation, message)])
        }
    }
    // Complete identity and budget validation before entering the much larger
    // layout worker, so the validator's transient stack frame is not live
    // during a real small-stack Lab render. All checks retain their order.
    @inline(never)
    private func validateLayoutRequest(_ request: LayoutRequest, textSpace: PreparedTextSpace?,
                                       unicodeText: Bool, accentText: Bool, authenticatedMacro: Bool) throws -> NativeOutcome? {
        func diagnostic(_ code: Diagnostic.Code, _ message: String, spans: [SourceSpan] = []) -> Diagnostic {
            self.diagnostic(code,message,spans:spans,sourceProfile:metrics.context == .w23CommonSource || metrics.context == .w23RawDataLiteral || metrics.context == .w24EverydaySource
                ? request.notation.draft.sources.primary.profile : .katex019)
        }
        if metrics.context == .w23RawDataLiteral {
            guard request.notation.draft.registry == (try RawDataContract.sourceRegistry),
                  request.notation.draft.sources.primary.profile == RawDataContract.sourceProfile,
                  request.notation.draft.producer == .compatibilityCompiler(revision:RawDataContract.compilerProducer) else {
                return .unsupported([diagnostic(.resourceMismatch,"Raw literal layout requires its exact pilot source/profile/producer")])
            }
        } else if request.notation.draft.nodes.contains(where:{ $0.rawDataAnnotation != nil }) {
            return .unsupported([diagnostic(.resourceMismatch,"Raw data metadata requires its separate literal preparation context")])
        }
        if metrics.context == .w24EverydaySource {
            let oldMatch = textSpace == nil && request.notation.draft.sources.primary.profile == W24Contract.sourceProfile
                && request.notation.draft.producer == .compatibilityCompiler(revision:W24Contract.compilerProducer)
            let textMatch = textSpace != nil && (accentText
                ? request.notation.draft.sources.primary.profile == .katex0191TextV3 && request.notation.draft.producer == .compatibilityCompiler(revision:TextCompilationContract.accentCompilerProducer)
                : unicodeText
                ? request.notation.draft.sources.primary.profile == .katex0191TextV2 && request.notation.draft.producer == .compatibilityCompiler(revision:TextCompilationContract.unicodeCompilerProducer)
                : request.notation.draft.sources.primary.profile == .katex0191TextV1 && request.notation.draft.producer == .compatibilityCompiler(revision:TextCompilationContract.compilerProducer))
            let macroScripts = request.profile == .rhoeTeXMacroScriptsV1
            let macroStructures = request.profile == .rhoeTeXMacroStructuresV1
            let macroSharedV11 = request.profile == .rhoeTeXMacroSharedV11
            let macroSharedV15 = request.profile == .rhoeTeXMacroSharedV15
            let macroSharedV14 = request.profile == .rhoeTeXMacroSharedV14
            let macroSharedV13 = request.profile == .rhoeTeXMacroSharedV13
            let macroSharedV12 = request.profile == .rhoeTeXMacroSharedV12
            let macroSharedV10 = request.profile == .rhoeTeXMacroSharedV10
            let macroSharedV9 = request.profile == .rhoeTeXMacroSharedV9
            let macroSharedV8 = request.profile == .rhoeTeXMacroSharedV8
            let macroSharedV7 = request.profile == .rhoeTeXMacroSharedV7
            let macroSharedV6 = request.profile == .rhoeTeXMacroSharedV6
            let macroSharedV5 = request.profile == .rhoeTeXMacroSharedV5
            let macroSharedV4 = request.profile == .rhoeTeXMacroSharedV4
            let macroSharedV3 = request.profile == .rhoeTeXMacroSharedV3
            let macroSharedV2 = request.profile == .rhoeTeXMacroSharedV2 || macroSharedV3 || macroSharedV4 || macroSharedV5 || macroSharedV6 || macroSharedV7 || macroSharedV8 || macroSharedV9 || macroSharedV10 || macroSharedV11 || macroSharedV12 || macroSharedV13 || macroSharedV14 || macroSharedV15
            let macroShared = request.profile == .rhoeTeXMacroSharedV1 || macroSharedV2
            let macroBuiltins = request.profile == .rhoeTeXMacroBuiltinsV1 || macroShared
            let macroDefinitionsV2 = request.profile == .rhoeTeXMacroDefinitionsV2 || macroBuiltins
            let macroDefinitions = request.profile == .rhoeTeXMacroDefinitionsV1 || macroDefinitionsV2
            let macroExtendedStructures = request.profile == .rhoeTeXMacroStructuresV2 || macroDefinitions
            let macroMatch = authenticatedMacro && (macroShared ? textSpace != nil : textSpace == nil) && (request.profile == .rhoeTeXMacroSymbolsV1 || macroScripts || macroStructures || macroExtendedStructures)
                && request.notation.schemaVersion == (macroSharedV15 ? MacroCompilationContract.sharedV15NotationSchemaVersion : macroSharedV14 ? MacroCompilationContract.sharedV14NotationSchemaVersion : macroSharedV13 ? MacroCompilationContract.sharedV13NotationSchemaVersion : macroSharedV12 ? MacroCompilationContract.sharedV12NotationSchemaVersion : macroSharedV11 ? MacroCompilationContract.sharedV11NotationSchemaVersion : macroSharedV10 ? MacroCompilationContract.sharedV10NotationSchemaVersion : macroSharedV9 ? MacroCompilationContract.sharedV9NotationSchemaVersion : macroSharedV8 ? MacroCompilationContract.sharedV8NotationSchemaVersion : macroSharedV7 ? MacroCompilationContract.sharedV7NotationSchemaVersion : macroSharedV6 ? MacroCompilationContract.sharedV6NotationSchemaVersion : macroSharedV5 ? MacroCompilationContract.sharedV5NotationSchemaVersion : macroSharedV4 ? MacroCompilationContract.sharedV4NotationSchemaVersion : macroSharedV3 ? MacroCompilationContract.sharedV3NotationSchemaVersion : macroSharedV2 ? MacroCompilationContract.sharedV2NotationSchemaVersion : macroShared ? MacroCompilationContract.sharedNotationSchemaVersion : macroBuiltins ? MacroCompilationContract.builtinsNotationSchemaVersion : macroDefinitionsV2 ? MacroCompilationContract.definitionsV2NotationSchemaVersion : macroDefinitions ? MacroCompilationContract.definitionsNotationSchemaVersion : macroExtendedStructures ? MacroCompilationContract.structuresV2NotationSchemaVersion : macroStructures ? MacroCompilationContract.structuresNotationSchemaVersion : macroScripts ? MacroCompilationContract.scriptsNotationSchemaVersion : MacroCompilationContract.notationSchemaVersion)
                && request.notation.draft.sources.primary.profile == W24Contract.sourceProfile
                && request.notation.draft.producer == .compatibilityCompiler(revision: macroSharedV15 ? MacroCompilationContract.sharedV15CompilerProducer : macroSharedV14 ? MacroCompilationContract.sharedV14CompilerProducer : macroSharedV13 ? MacroCompilationContract.sharedV13CompilerProducer : macroSharedV12 ? MacroCompilationContract.sharedV12CompilerProducer : macroSharedV11 ? MacroCompilationContract.sharedV11CompilerProducer : macroSharedV10 ? MacroCompilationContract.sharedV10CompilerProducer : macroSharedV9 ? MacroCompilationContract.sharedV9CompilerProducer : macroSharedV8 ? MacroCompilationContract.sharedV8CompilerProducer : macroSharedV7 ? MacroCompilationContract.sharedV7CompilerProducer : macroSharedV6 ? MacroCompilationContract.sharedV6CompilerProducer : macroSharedV5 ? MacroCompilationContract.sharedV5CompilerProducer : macroSharedV4 ? MacroCompilationContract.sharedV4CompilerProducer : macroSharedV3 ? MacroCompilationContract.sharedV3CompilerProducer : macroSharedV2 ? MacroCompilationContract.sharedV2CompilerProducer : macroShared ? MacroCompilationContract.sharedCompilerProducer : macroBuiltins ? MacroCompilationContract.builtinsCompilerProducer : macroDefinitionsV2 ? MacroCompilationContract.definitionsV2CompilerProducer : macroDefinitions ? MacroCompilationContract.definitionsCompilerProducer : macroExtendedStructures ? MacroCompilationContract.structuresV2CompilerProducer : macroStructures ? MacroCompilationContract.structuresCompilerProducer : macroScripts ? MacroCompilationContract.scriptsCompilerProducer : MacroCompilationContract.compilerProducer)
            guard request.notation.draft.registry == (try W24Contract.sourceRegistry), oldMatch || textMatch || macroMatch else {
                return .unsupported([diagnostic(.resourceMismatch,"W24 layout requires its exact everyday source/profile/producer")])
            }
        } else if request.notation.draft.nodes.contains(where: { $0.negatedRelationIntent != nil }) {
            return .unsupported([diagnostic(.resourceMismatch,"Relation composition requires its explicit W24 preparation context")])
        }
        if metrics.context == .w23CommonSource {
            guard request.notation.draft.registry == (try W23Contract.sourceRegistry),
                  request.notation.draft.sources.primary.profile == W23Contract.sourceProfile,
                  request.notation.draft.producer == .compatibilityCompiler(revision:W23Contract.compilerProducer) else {
                return .unsupported([diagnostic(.resourceMismatch,"W23 layout requires its exact common source/profile/producer")])
            }
        }
        guard (request.profile == metrics.context.layoutProfile || (authenticatedMacro && metrics.context == .w24EverydaySource && (request.profile == .rhoeTeXMacroSymbolsV1 || request.profile == .rhoeTeXMacroScriptsV1 || request.profile == .rhoeTeXMacroStructuresV1 || request.profile == .rhoeTeXMacroStructuresV2 || request.profile == .rhoeTeXMacroDefinitionsV1 || request.profile == .rhoeTeXMacroDefinitionsV2 || request.profile == .rhoeTeXMacroBuiltinsV1 || request.profile == .rhoeTeXMacroSharedV1 || request.profile == .rhoeTeXMacroSharedV2 || (request.profile == .rhoeTeXMacroSharedV3 || (request.profile == .rhoeTeXMacroSharedV4 || (request.profile == .rhoeTeXMacroSharedV5 || (request.profile == .rhoeTeXMacroSharedV6 || (request.profile == .rhoeTeXMacroSharedV7 || (request.profile == .rhoeTeXMacroSharedV8 || (request.profile == .rhoeTeXMacroSharedV9 || (request.profile == .rhoeTeXMacroSharedV10 || (request.profile == .rhoeTeXMacroSharedV11 || (request.profile == .rhoeTeXMacroSharedV12 || (request.profile == .rhoeTeXMacroSharedV13 || (request.profile == .rhoeTeXMacroSharedV14 || request.profile == .rhoeTeXMacroSharedV15))))))))))))))), request.resources == metrics.closure else {
            return .unsupported([diagnostic(.resourceMismatch, "Layout requires its exact prepared KaTeX profile/closure")])
        }
        let expectedContract = metrics.context.usesFeatureContract ? FeatureContract.revision : metrics.context.usesAuthoringContract ? AuthoringContract.revision : metrics.context.usesTableContract ? TableContract.revision : metrics.context.usesOperatorDelimiterContract ? OperatorDelimiterContract.revision : metrics.context.usesFontStyleContract ? FontStyleContract.revision :
            (metrics.context.usesSymbolContract ? SymbolAtomContract.revision : nil)
        guard request.notation.draft.atomContractRevision == expectedContract,
              (!metrics.context.usesSymbolContract || request.notation.schemaVersion == (request.profile == .rhoeTeXMacroSharedV15 && authenticatedMacro ? MacroCompilationContract.sharedV15NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV14 && authenticatedMacro ? MacroCompilationContract.sharedV14NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV13 && authenticatedMacro ? MacroCompilationContract.sharedV13NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV12 && authenticatedMacro ? MacroCompilationContract.sharedV12NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV11 && authenticatedMacro ? MacroCompilationContract.sharedV11NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV10 && authenticatedMacro ? MacroCompilationContract.sharedV10NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV9 && authenticatedMacro ? MacroCompilationContract.sharedV9NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV8 && authenticatedMacro ? MacroCompilationContract.sharedV8NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV7 && authenticatedMacro ? MacroCompilationContract.sharedV7NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV6 && authenticatedMacro ? MacroCompilationContract.sharedV6NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV5 && authenticatedMacro ? MacroCompilationContract.sharedV5NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV4 && authenticatedMacro ? MacroCompilationContract.sharedV4NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV3 && authenticatedMacro ? MacroCompilationContract.sharedV3NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV2 && authenticatedMacro ? MacroCompilationContract.sharedV2NotationSchemaVersion : request.profile == .rhoeTeXMacroSharedV1 && authenticatedMacro ? MacroCompilationContract.sharedNotationSchemaVersion : textSpace == nil
                  ? (authenticatedMacro ? (request.profile == .rhoeTeXMacroBuiltinsV1 ? MacroCompilationContract.builtinsNotationSchemaVersion : request.profile == .rhoeTeXMacroDefinitionsV2 ? MacroCompilationContract.definitionsV2NotationSchemaVersion : request.profile == .rhoeTeXMacroDefinitionsV1 ? MacroCompilationContract.definitionsNotationSchemaVersion : request.profile == .rhoeTeXMacroStructuresV2 ? MacroCompilationContract.structuresV2NotationSchemaVersion : request.profile == .rhoeTeXMacroStructuresV1 ? MacroCompilationContract.structuresNotationSchemaVersion : request.profile == .rhoeTeXMacroScriptsV1 ? MacroCompilationContract.scriptsNotationSchemaVersion : MacroCompilationContract.notationSchemaVersion) : metrics.context.notationSchemaVersion) : accentText ? TextCompilationContract.accentNotationSchemaVersion : unicodeText ? TextCompilationContract.unicodeNotationSchemaVersion : TextCompilationContract.notationSchemaVersion)) else {
            return .unsupported([diagnostic(.resourceMismatch, "Notation requires its explicit preparation context/schema; historical contexts stay frozen")])
        }
        if metrics.context.usesFontStyleContract && request.notation.draft.registry != metrics.selection?.registry {
            return .unsupported([diagnostic(.resourceMismatch, "Font layout requires its selected registry identity")])
        }
        if !metrics.context.usesFeatureDotlessContract {
            // The additive shared enum is decodable in schema8. Historical
            // contexts still reject its new provenance even in a manual DTO
            // carrying an old registry identity; physical target glyphs remain
            // available through their original, separately admitted tuples.
            for node in request.notation.draft.nodes {
                if let expansion = node.origin.expansions.first(where: { $0.pinnedDefinition?.recipe == .dualOutputDotless }) {
                    return .unsupported([diagnostic(.resourceMismatch,
                        "Dual-output dotless provenance requires its explicit dotless preparation context",
                        spans: [expansion.invocation])])
                }
            }
        }
        guard request.nominalSize.value <= 4096, request.notation.draft.nodes.count <= 16_384 else {
            return .unsupported([diagnostic(.resourceExhausted, "First-slice size/node limit exceeded")])
        }
        if metrics.context.usesAuthoringStretchContract && !(0.02 * request.nominalSize.value > 0) {
            return .failed([diagnostic(.resourceExhausted, "Unrepresentable stretch physical style scale")])
        }
        return nil
    }
    private func diagnostic(_ code: Diagnostic.Code, _ message: String, spans: [SourceSpan] = [], sourceProfile: SourceProfile = .katex019) -> Diagnostic {
        .init(code: code, severity: .error, backend: .layout, sourceProfile: sourceProfile, spans: spans, message: message)
    }
}

struct Unsupported: Error { let message: String; let spans: [SourceSpan] }

struct Style {
    let level: Int // display, text, script, scriptscript
    let cramped: Bool
    var multiplier: Double { level < 2 ? 1 : (level == 2 ? 0.7 : 0.5) }
    var math: MathStyle { [.display, .text, .script, .scriptScript][level] }
    var parameters: KaTeXParameters { .init(style: math) }
    var sup: Self { .init(level: min(3, max(2, level + 1)), cramped: cramped) }
    var sub: Self { .init(level: min(3, max(2, level + 1)), cramped: true) }
    var numerator: Self { .init(level: min(3, level + 1), cramped: cramped) }
    var denominator: Self { .init(level: min(3, level + 1), cramped: true) }
    var cramp: Self { .init(level: level, cramped: true) }
    static func explicit(_ value: MathStyle) -> Self {
        switch value {
        case .display: .init(level: 0, cramped: false)
        case .text: .init(level: 1, cramped: false)
        case .script: .init(level: 2, cramped: false)
        case .scriptScript: .init(level: 3, cramped: false)
        }
    }
}

struct Ink {
    var minX, minY, maxX, maxY: Double
    func translated(_ x: Double, _ y: Double) -> Self {
        .init(minX: minX + x, minY: minY + y, maxX: maxX + x, maxY: maxY + y)
    }
    func union(_ other: Self) -> Self {
        .init(minX: min(minX, other.minX), minY: min(minY, other.minY),
              maxX: max(maxX, other.maxX), maxY: max(maxY, other.maxY))
    }
}

enum Primitive {
    case glyph(KaTeXFace, GlyphID, Double, Double, Double, NodeID)
    case rule(Double, Double, Double, Double, NodeID)
    case paintedRule(Double, Double, Double, Double, NodeID, DisplayColor)
    case polygon([MathPoint], Double, Double, NodeID)
    case radical(Int, Double, Double, Double, Double, NodeID) // shape, em, width, x, top
    case featurePath(FeaturePathDrawing, NodeID)
    case operatorPath(OperatorPathShape, Double, Double, Double, Double, NodeID) // shape, middle SVG units, em, x, top

    var operationCost: Int { if case .featurePath = self { return 4 }; if case .paintedRule = self { return 4 }; return 1 }

    func translated(_ x: Double, _ y: Double) -> Self {
        switch self {
        case .featurePath(let path, let node): .featurePath(path.translated(x, y), node)
        case .polygon(let points, let px, let py, let node): .polygon(points, px + x, py + y, node)
        case .glyph(let face, let glyph, let size, let px, let py, let node):
            .glyph(face, glyph, size, px + x, py + y, node)
        case .rule(let px, let py, let w, let h, let node): .rule(px + x, py + y, w, h, node)
        case .paintedRule(let px, let py, let w, let h, let node, let color): .paintedRule(px + x, py + y, w, h, node, color)
        case .radical(let shape, let em, let width, let px, let top, let node):
            .radical(shape, em, width, px + x, top + y, node)
        case .operatorPath(let shape, let middle, let em, let px, let top, let node):
            .operatorPath(shape, middle, em, px + x, top + y, node)
        }
    }
}

struct FeatureScriptAnchor { let width, height, depth, italic: Double }

/// Baseline of a pinned KaTeX text accent relative to its base baseline.
/// The below case follows accent.ts's first-baseline vlist and its clearance
/// of base height + base depth + accent depth. Layout owns this geometry;
/// selecting a below accent remains a separate source/resource decision.
func sharedTextAccentBaseline(placement: SharedTextUnicodeV12.Placement,
                              baseHeight: Double, baseDepth: Double,
                              accentDepth: Double, xHeight: Double) -> Double {
    switch placement {
    case .above: baseHeight - min(baseHeight, xHeight) + max(0, accentDepth)
    case .below: -baseDepth
    }
}

struct Box {
    var featureSkew = 0.0
    var featureScriptAnchor: FeatureScriptAnchor?
    var width = 0.0, height = 0.0, depth = 0.0, italic = 0.0
    var atom: AtomClass = .ordinary
    var ink: Ink?
    var primitives: [Primitive] = []
    // Transparent schema4 math lists are flattened before outer spacing/bin cancellation.
    // Fragments retain local style; authored groups and atomic bold-symbol wrappers stop it.
    var fragments: [Box]?
    var localStyle: Style?
    var correctionFamily: KaTeXFace?
    var followingFamily: KaTeXFace?
    var isSymbol = false
    var isGlue = false
    // Source middle has no implicit class but remains a non-space neighbor.
    // Semantic atom and physical geometry remain independent and unchanged.
    var isClasslessMiddle = false
    mutating func add(_ child: Box, x: Double, y: Double) {
        height = max(height, child.height + y); depth = max(depth, child.depth - y)
        if let bounds = child.ink?.translated(x, y) { ink = ink.map { $0.union(bounds) } ?? bounds }
        primitives.append(contentsOf: child.primitives.map { $0.translated(x, y) })
    }
    mutating func addRule(x: Double, y: Double, width: Double, height: Double, node: NodeID) {
        let bounds = Ink(minX: x, minY: y, maxX: x + width, maxY: y + height)
        ink = ink.map { $0.union(bounds) } ?? bounds
        self.height = max(self.height, y + height); depth = max(depth, -y)
        primitives.append(.rule(x, y, width, height, node))
    }
}

struct Worker {
    let request: LayoutRequest
    let metrics: PreparedKaTeXMetrics
    var textSpace: PreparedTextSpace? = nil
    var styledSpaces: PreparedStyledTextSpaces? = nil
    var unicodeText: Bool = false
    var accentText: Bool = false
    var authenticatedMacro: Bool = false
    var nominal: Double { request.nominalSize.value }

    func run() throws -> LayoutResult {
        let draft = request.notation.draft
        let nodes = Dictionary(uniqueKeysWithValues: draft.nodes.map { ($0.id, $0) })
        var textStyles: [NodeID: TextStyleIntent] = [:]
        if styledSpaces != nil {
            var pending: [(NodeID, TextStyleIntent?)] = [(draft.root, nil)]
            while let (id, inherited) = pending.popLast() {
                guard let node = nodes[id] else { throw ContractError.invalid("Missing text style node") }
                var current = inherited
                if let scope = node.textIntent?.scopeContent { current = scope.effectiveStyle }
                if node.textIntent?.isMathTransition == true { current = nil }
                if let current {
                    if node.textIntent?.leafContent != nil { textStyles[id] = current }
                    if node.textIntent?.groupedAccent != nil { textStyles[id] = current }
                }
                guard node.kind.children.count <= request.notation.budgets.nodes - pending.count else {
                    throw ContractError.limitExceeded("Styled text traversal")
                }
                for child in node.kind.children.reversed() { pending.append((child, current)) }
            }
        }
        var styles: [NodeID: Style] = [:]
        var nameScopes: [NodeID: BuiltinNameScope] = [:]
        var order: [NodeID] = []
        var stack: [(NodeID, Style, Int, MathAlphabet?)] = [(draft.root, .init(level: draft.mode == .display ? 0 : 1, cramped: false), 1, nil)]
        while let (id, inherited, depth, inheritedAlphabet) = stack.popLast() {
            guard depth <= 128 else { throw ContractError.limitExceeded("C layout depth limit 128") }
            guard let node = nodes[id] else { throw ContractError.invalid("Missing validated node") }
            let alphabet = node.fontScope ?? inheritedAlphabet
            nameScopes[id] = .init(alphabet: alphabet)
            var style = inherited
            if metrics.context.usesFontStyleContract, let explicit = node.mathStyle { style = .explicit(explicit) }
            if case .fraction(_, _, let override, _) = node.kind {
                if override == .display { style = .init(level: 0, cramped: false) }
                if override == .text { style = .init(level: 1, cramped: false) }
            }
            if metrics.context.usesFeatureContract, let fraction = node.generalizedFractionIntent {
                style = FeatureGeometry.style(fraction, inherited: inherited)
            }
            styles[id] = style; order.append(id)
            for child in node.kind.children {
                let next: Style
                let nextAlphabet: MathAlphabet?
                switch node.kind {
                case .fraction(let numerator, _, _, _): next = child == numerator ? style.numerator : style.denominator
                // Pinned sqrt.ts: cramped radicand; degree always uncramped SCRIPTSCRIPT.
                case .radical(let radicand, _): next = child == radicand ? style.cramp : .init(level: 3, cramped: false)
                case .scripts(let base, let lower, _, _): next = child == base ? style : (child == lower ? style.sub : style.sup)
                case .row(let children) where node.stretchArrowIntent != nil:
                    next = child == children.first ? style.sup : style.sub
                case .table(_, let intent): next = .explicit(intent.rowTags.contains(where: { $0.label == child }) ? .text : intent.cellStyle)
                case .group where metrics.context.usesFeatureContract && node.decorationIntent != nil:
                    let kind = node.decorationIntent!.kind
                    next = kind.recipe == .brace ? .explicit(.display)
                        : (metrics.context.usesCompatibilityStretchContract && kind.placement == .below) || kind == .underline ? style : style.cramp
                default: next = style
                }
                if case .table(_, let intent) = node.kind, intent.resetsCellFont { nextAlphabet = nil }
                else { nextAlphabet = alphabet }
                stack.append((child, next, depth + 1, nextAlphabet))
            }
        }
        var boxes: [NodeID: Box] = [:]
        var featureBudget = FeatureWorkBudget()
        var decorationBudget = TableDecorationBudget(drawOperations: request.notation.budgets.drawOperations)
        for id in order.reversed() {
            guard let node = nodes[id], let style = styles[id] else { throw ContractError.invalid("Missing layout state") }
            func child(_ id: NodeID) throws -> Box {
                guard let value = boxes[id] else { throw ContractError.invalid("Missing child layout") }
                return value
            }
            let em = nominal * style.multiplier
            var box: Box
            switch node.kind {
            case .table(let rows, let intent):
                box = try table(node, rows: rows, intent: intent, style: style, boxes: boxes,
                                nodes: nodes, decorationBudget: &decorationBudget)
            case .atom:
                box = try layoutAtom(node, style: style, nodes: nodes, textStyles: textStyles, nameScopes: nameScopes)
            case .group:
                box = try layoutSeparated_group(node, style: style, nodes: nodes, boxes: boxes, textStyles: textStyles, nameScopes: nameScopes, featureBudget: &featureBudget)
            case .row(let ids):
                if let enclosure = node.presentationIntent?.enclosure {
                    guard ids.count == 1 else { throw ContractError.invalid("Invalid enclosure body") }
                    let body = try child(ids[0])
                    if enclosure == .angl {
                        let geometry = try EnclosureGeometry.angl(width: body.width, height: body.height, depth: body.depth,
                            em: em, rule: style.parameters.rule * em)
                        try preflightCombination([body], additionalOperations: geometry.marks.count)
                        var result = Box(); result.add(body, x: geometry.offset, y: 0)
                        for mark in geometry.marks {
                            result.primitives.append(.polygon(try EnclosureGeometry.points(mark), 0, 0, node.id))
                            result.ink = result.ink.map { $0.union(mark.ink) } ?? mark.ink
                        }
                        result.width = geometry.width; result.height = geometry.top; result.depth = -geometry.bottom
                        result.atom = .ordinary; result.fragments = nil; result.italic = 0
                        box = result; break
                    }
                    if enclosure == .phase {
                        let phase = try EnclosureGeometry.phase(width: body.width, height: body.height, depth: body.depth,
                            em: em, nominal: nominal, xHeight: KaTeXParameters(style: .text).xHeight * nominal)
                        try preflightCombination([body], additionalOperations: 1)
                        var result = Box(); result.add(body, x: phase.offset, y: 0)
                        result.primitives.append(.polygon(try EnclosureGeometry.points(phase.mark), 0, 0, node.id))
                        result.ink = result.ink.map { $0.union(phase.mark.ink) } ?? phase.mark.ink
                        result.width = body.width + phase.offset; result.height = max(body.height, phase.mark.ink.maxY)
                        result.depth = max(body.depth, -phase.mark.ink.minY)
                        result.atom = .ordinary; result.fragments = nil; result.italic = 0
                        box = result; break
                    }
                    let marks = try EnclosureGeometry.marks(enclosure, width: body.width, height: body.height, depth: body.depth,
                        em: em, xHeight: style.parameters.xHeight * em,
                        character: EnclosureGeometry.isCharacter(ids[0], nodes: nodes))
                    try preflightCombination([body], additionalOperations: marks.count)
                    var result = Box(); result.add(body, x: 0, y: 0)
                    for mark in marks {
                        result.primitives.append(.polygon(try EnclosureGeometry.points(mark), 0, 0, node.id))
                        result.ink = result.ink.map { $0.union(mark.ink) } ?? mark.ink
                    }
                    result.width = body.width
                    result.height = try EnclosureGeometry.logicalHeight(enclosure, bodyHeight: body.height, xHeight: style.parameters.xHeight * em, nominal: nominal, rule: style.parameters.rule)
                    result.depth = body.depth
                    result.atom = .ordinary; result.fragments = nil; result.italic = 0
                    box = result; break
                }
                if let presentation = node.presentationIntent, presentation.isBox {
                    guard ids.count == 1 else { throw ContractError.invalid("Invalid color-box body") }
                    let body = try child(ids[0])
                    let pad = 0.3 * em, border = presentation.usesForegroundBorder || presentation.borderColor != nil ? 0.04 * em : 0
                    let vertical = pad + border, width = body.width + 2 * pad
                    let bottom = -body.depth - vertical, height = body.height + body.depth + 2 * vertical
                    guard width > 0, height > 0 else { throw ContractError.invalid("Invalid color-box geometry") }
                    var result = Box(); result.width = width; result.height = body.height + vertical; result.depth = body.depth + vertical
                    if !presentation.usesForegroundBorder {
                        result.primitives.append(.paintedRule(0, bottom, width, height, node.id, presentation.color))
                        if presentation.color.alpha > 0 { result.ink = .init(minX: 0, minY: bottom, maxX: width, maxY: bottom + height) }
                    }
                    if presentation.usesForegroundBorder {
                        result.primitives += [.rule(0, bottom, width, border, node.id),
                            .rule(0, bottom + height - border, width, border, node.id),
                            .rule(0, bottom + border, border, height - 2 * border, node.id),
                            .rule(width - border, bottom + border, border, height - 2 * border, node.id)]
                        result.ink = .init(minX: 0, minY: bottom, maxX: width, maxY: bottom + height)
                    } else if let stroke = presentation.borderColor, border > 0 {
                        result.primitives += [.paintedRule(0, bottom, width, border, node.id, stroke),
                            .paintedRule(0, bottom + height - border, width, border, node.id, stroke),
                            .paintedRule(0, bottom + border, border, height - 2 * border, node.id, stroke),
                            .paintedRule(width - border, bottom + border, border, height - 2 * border, node.id, stroke)]
                        if stroke.alpha > 0 { result.ink = .init(minX: 0, minY: bottom, maxX: width, maxY: bottom + height) }
                    }
                    result.add(body, x: pad, y: 0); result.atom = .ordinary; result.fragments = nil
                    box = result; break
                }
                if let arrow = node.stretchArrowIntent {
                    guard ids.count == (arrow.hasLower ? 2 : 1) else { throw ContractError.invalid("Invalid labelled arrow") }
                    box = try labelledArrow(node, arrow: arrow, upper: child(ids[0]),
                                            lower: arrow.hasLower ? child(ids[1]) : nil,
                                            style: style, work: &featureBudget)
                    break
                }
                if let space = node.spaceIntent {
                    box = try authoringSpace(space, node: node, style: style)
                    break
                }
                if metrics.context.usesOperatorDelimiterContract, let glue = node.glueIntent {
                    if metrics.context == .authoringPrimary && glue.mu < 0 {
                        throw unsupported(node, "Negative legacy glue is reserved and unselected in authoring primary")
                    }
                    box = Box(); box.width = glue.mu / 18 * style.parameters.quad * em; box.isGlue = true
                    break
                }
                if metrics.context.usesOperatorDelimiterContract, node.fenceIntent != nil {
                    box = try fence(node, nodes: nodes, styles: styles, boxes: boxes)
                    break
                }
                if metrics.context.usesFontStyleContract {
                    let values = try ids.map(child)
                    try preflightCombination(values)
                    box = try fontStyleRow(values, fallback: style)
                    if let accent = node.textIntent?.groupedAccent {
                        let command = accent.command
                        guard request.profile == .rhoeTeXMacroSharedV15, let styledSpaces else {
                            throw unsupported(node, "Grouped accent requires its authenticated text resources")
                        }
                        let face = try textFace(textStyles[id], node: node)
                        let mark = try styledTextGlyph(command.presentationScalar, face: face, em: em, node: node, resources: styledSpaces)
                        try preflightCombination([box, mark], additionalOperations: 0)
                        let body = box
                        var result = Box()
                        if command == .circled {
                            result.width = max(body.width, mark.width)
                            result.add(body, x: (result.width - body.width) / 2, y: 0)
                            result.add(mark, x: (result.width - mark.width) / 2 + body.featureSkew, y: -0.2 * em)
                        } else {
                            result.width = body.width
                            let y = sharedTextAccentBaseline(placement: command == .cedilla ? .below : .above,
                                baseHeight: body.height, baseDepth: body.depth, accentDepth: mark.depth,
                                xHeight: style.parameters.xHeight * em)
                            result.add(body, x: 0, y: 0)
                            result.add(mark, x: (body.width - mark.width) / 2 + body.featureSkew, y: y)
                        }
                        result.atom = .ordinary; result.fragments = nil; box = result
                        break
                    }
                    // A real text owner is one ordinary math atom. Its
                    // internal letters and math transitions must not leak
                    // as fragments into the enclosing math list.
                    if textSpace != nil, node.textIntent?.scopeContent != nil {
                        box.fragments = nil; box.atom = .ordinary; box.isSymbol = false
                        box.correctionFamily = nil; box.followingFamily = nil; box.italic = 0
                    }
                    break
                }
                var children = try ids.map(child)
                if metrics.context.usesSymbolContract && children.count > 1 {
                    // TeX make_ord/conversion: an unscripted text-font character
                    // before a same-family character loses only its effective IC.
                    // The current closed mathit semantics come from a validated
                    // pinned recipe, never a font filename or source-string scan.
                    for i in 0..<(children.count - 1) {
                        if let scalar = textItalicCapital(ids[i], nodes: nodes, allowScripts: false),
                           textItalicCapital(ids[i + 1], nodes: nodes, allowScripts: true) != nil,
                           let metric = KaTeXMetrics.character(scalar, face: .mainItalic) {
                            children[i].width -= metric.italic * em
                            children[i].italic = 0
                        }
                    }
                }
                // Pinned buildHTML.ts bin cancellation; mutate only spacing classes.
                for i in children.indices {
                    if children[i].atom == .binary {
                        let left = i == 0 ? nil : children[i - 1].atom
                        let right = i + 1 == children.count ? nil : children[i + 1].atom
                        if left == nil || [.binary, .open, .relation, .operator, .punctuation].contains(left!) ||
                            right == nil || [.relation, .close, .punctuation].contains(right!) { children[i].atom = .ordinary }
                    }
                }
                var row = Box()
                for i in children.indices {
                    if i > 0 {
                        row.width += spacing(children[i - 1].atom, children[i].atom, tight: style.level >= 2,
                            symbols: metrics.context.usesSymbolContract) * style.parameters.quad * em
                    }
                    row.add(children[i], x: row.width, y: 0); row.width += children[i].width
                }
                box = row
            case .fraction:
                box = try layoutSeparated_fraction(node, style: style, nodes: nodes, boxes: boxes, textStyles: textStyles, nameScopes: nameScopes)
            case .radical:
                box = try layoutSeparated_radical(node, style: style, nodes: nodes, boxes: boxes, textStyles: textStyles, nameScopes: nameScopes)
            case .scripts:
                box = try layoutSeparated_scripts(node, style: style, nodes: nodes, boxes: boxes, textStyles: textStyles, nameScopes: nameScopes)
            case .largeOperator:
                box = try layoutSeparated_largeOperator(node, style: style, nodes: nodes, boxes: boxes, textStyles: textStyles, nameScopes: nameScopes)
            }
            if metrics.context.usesOperatorDelimiterContract, let intent = node.operatorIntent,
               intent.definition?.kind != .symbol {
                if let character = mathopCharacter(node, nodes: nodes, boxes: boxes) { box = character }
                box = try sealOperator(box, intent: intent, style: style, node: node)
            }
            if metrics.context.usesFontStyleContract {
                box.localStyle = style
                if let override = node.atomClassOverride { box.atom = override; box.fragments = nil; box.isClasslessMiddle = false }
            }
            if metrics.context.usesFeatureContract {
                try preflightCombination([box])
            }
            guard box.primitives.count <= request.notation.budgets.drawOperations else {
                throw ContractError.limitExceeded("C layout primitive budget")
            }
            boxes[id] = box
        }
        guard let intrinsicRoot = boxes[draft.root] else { throw ContractError.invalid("Missing root layout") }
        var root = intrinsicRoot
        if let width = request.equationWidth {
            let placement = try EquationWidthPlacement.plan(width:width.value,
                body:.init(width:root.width, minX:root.ink?.minX ?? 0, maxX:root.ink?.maxX ?? root.width),
                labels:[], left:false, gap:0)
            if root.width != width.value {
                var framed = Box(); framed.add(root, x:placement.bodyX, y:0); framed.width = width.value
                root = framed
            }
        }
        if metrics.context.usesAuthoringContract && root.width < 0, let node = nodes[draft.root] {
            throw unsupported(node, "Signed root advance cannot be represented by the public formula metrics")
        }
        if metrics.context.usesFeatureContract { try preflightFeatureOutput(root.primitives) }
        var operations: [DisplayOperation] = []
        for primitive in root.primitives {
            switch primitive {
            case .polygon(let vertices, let x, let y, let node):
                guard let first = vertices.first else { throw ContractError.invalid("Empty enclosure path") }
                var path: [PathElement] = [.move(try point(first.x.value + x, first.y.value + y))]
                for vertex in vertices.dropFirst() { path.append(.line(try point(vertex.x.value + x, vertex.y.value + y))) }
                path.append(.close); operations.append(.fillPath(path, node: node))
            case .featurePath(let path, let node):
                operations.append(.pushState)
                operations.append(.clip(try rect(path.clip.minX, path.clip.minY, path.clip.maxX - path.clip.minX, path.clip.maxY - path.clip.minY)))
                operations.append(.fillPath(try path.elements(), node: node))
                operations.append(.popState)
            case .glyph(let face, let glyph, let size, let x, let y, let node):
                operations.append(.glyphs(.init(font: face.fontID, pointSize: try DrawingPoints(size),
                    glyphs: [.init(glyph: glyph, position: try point(x, y))], node: node)))
            case .rule(let x, let y, let w, let h, let node):
                operations.append(.fillRule(try rect(x, y, w, h), node: node))
            case .paintedRule(let x, let y, let w, let h, let node, let color):
                operations.append(.pushState); operations.append(.setFillColor(color))
                operations.append(.fillRule(try rect(x, y, w, h), node: node)); operations.append(.popState)
            case .radical(let shape, let em, let width, let x, let top, let node):
                operations.append(.fillPath(try RadicalGeometry.path(shape: shape, width: width, em: em, x: x, top: top), node: node))
            case .operatorPath(let shape, let middle, let em, let x, let top, let node):
                operations.append(.fillPath(try OperatorGeometry.path(shape: shape, middle: middle, em: em, x: x, top: top), node: node))
            }
        }
        operations = try PresentationPaint.apply(operations, notation: request.notation).operations
        let ink = root.ink ?? .init(minX: 0, minY: 0, maxX: 0, maxY: 0)
        let publicInk: MathRect
        if metrics.context.usesEmptyFractionPolicy {
            guard let rootNode = nodes[draft.root] else { throw ContractError.invalid("Missing F0 ink root") }
            publicInk = try EmptyFractionInkBounds.rect(for: root, root: rootNode, nodes: nodes)
        } else {
            publicInk = try rect(ink.minX, ink.minY, ink.maxX - ink.minX, ink.maxY - ink.minY)
        }
        let rootAxisMultiplier: Double
        if metrics.context == .w23RawDataLiteral {
            rootAxisMultiplier = try rawLiteralRootAxisStyle(root: draft.root, nodes: nodes, styles: styles).multiplier
        } else {
            rootAxisMultiplier = metrics.context.usesFontStyleContract ? (styles[draft.root]?.multiplier ?? 1) : 1
        }
        let formula = try FormulaMetrics(advance: DrawingPoints(root.width), ascent: DrawingPoints(max(0, root.height)),
            descent: DrawingPoints(max(0, root.depth)), mathAxis: DrawingPoints(nominal * 0.25 *
                rootAxisMultiplier),
            inkBounds: publicInk)
        let list = try DisplayList(profile: request.profile, resources: request.resources, metrics: formula,
            producer: .layoutEngine(revision: authenticatedMacro ? (request.profile == .rhoeTeXMacroSharedV15 ? "RC1.S2.C.katex.macro.shared.v15" : (request.profile == .rhoeTeXMacroSharedV14 || request.profile == .rhoeTeXMacroSharedV15) ? "RC1.S2.C.katex.macro.shared.v14" : (request.profile == .rhoeTeXMacroSharedV13 || (request.profile == .rhoeTeXMacroSharedV14 || request.profile == .rhoeTeXMacroSharedV15)) ? "RC1.S2.C.katex.macro.shared.v13" : (request.profile == .rhoeTeXMacroSharedV12 || (request.profile == .rhoeTeXMacroSharedV13 || (request.profile == .rhoeTeXMacroSharedV14 || request.profile == .rhoeTeXMacroSharedV15))) ? "RC1.S2.C.katex.macro.shared.v12" : request.profile == .rhoeTeXMacroSharedV11 ? "RC1.S2.C.katex.macro.shared.v11" : request.profile == .rhoeTeXMacroSharedV10 ? "RC1.S2.C.katex.macro.shared.v10" : request.profile == .rhoeTeXMacroSharedV9 ? "RC1.S2.C.katex.macro.shared.v9" : request.profile == .rhoeTeXMacroSharedV8 ? "RC1.S2.C.katex.macro.shared.v8" : request.profile == .rhoeTeXMacroSharedV7 ? "RC1.S2.C.katex.macro.shared.v7" : request.profile == .rhoeTeXMacroSharedV6 ? "RC1.S2.C.katex.macro.shared.v6" : request.profile == .rhoeTeXMacroSharedV5 ? "RC1.S2.C.katex.macro.shared.v5" : request.profile == .rhoeTeXMacroSharedV4 ? "RC1.S2.C.katex.macro.shared.v4" : request.profile == .rhoeTeXMacroSharedV3 ? "RC1.S2.C.katex.macro.shared.v3" : request.profile == .rhoeTeXMacroSharedV2 ? "RC1.S2.C.katex.macro.shared.v2" : request.profile == .rhoeTeXMacroSharedV1 ? "RC1.S2.C.katex.macro.shared.v1" : request.profile == .rhoeTeXMacroBuiltinsV1 ? "RC1.S2.C.katex.macro.builtins.v1" : request.profile == .rhoeTeXMacroDefinitionsV2 ? "RC1.S2.C.katex.macro.definitions.v2" : request.profile == .rhoeTeXMacroDefinitionsV1 ? "RC1.S2.C.katex.macro.definitions.v1" : request.profile == .rhoeTeXMacroStructuresV2 ? "RC1.S2.C.katex.macro.structures.v2" : request.profile == .rhoeTeXMacroStructuresV1 ? "RC1.S2.C.katex.macro.structures.v1" : request.profile == .rhoeTeXMacroScriptsV1 ? "RC1.S2.C.katex.macro.symbols-scripts.v1" : "RC1.S2.C.katex.macro.symbols.v1") : accentText ? "E26.C.katex-accent-text.v1" : unicodeText ? "E26.C.katex-unicode-text.v1" : styledSpaces != nil ? "E26.C.katex-styled-text.v2" : textSpace == nil ? KaTeXLayout(metrics: metrics).producerRevision : "E26.C.katex-text.v1"), operations: operations,
            budgets: request.notation.budgets, knownNodes: Set(draft.nodes.map(\.id)))
        return try LayoutResult(request: request, displayList: list)
    }

    /// Only the explicit literal pilot has metadata wrappers. Their original
    /// one-body row must be transparent to public root-axis style as well as
    /// glyph/spacing geometry. Real groups and other atomic boundaries stop the
    /// search. Ordinary singleton rows do not change the old root style; only
    /// crossing an authenticated metadata wrapper selects its actual body style.
    private func rawLiteralRootAxisStyle(root: NodeID, nodes: [NodeID: NotationNode],
                                         styles: [NodeID: Style]) throws -> Style {
        guard var result = styles[root] else { throw ContractError.invalid("Missing raw literal root style") }
        var id = root
        for _ in 0..<128 {
            guard let node = nodes[id] else { throw ContractError.invalid("Missing raw literal axis node") }
            guard case .row(let children) = node.kind, children.count == 1,
                  node.atomClassOverride == nil, node.operatorIntent == nil, node.fenceIntent == nil,
                  node.spaceIntent == nil, node.glueIntent == nil, node.decorationIntent == nil,
                  node.generalizedFractionIntent == nil else { return result }
            let child = children[0]
            if node.rawDataAnnotation != nil {
                guard let bodyStyle = styles[child] else { throw ContractError.invalid("Missing original raw body style") }
                result = bodyStyle
            }
            id = child
        }
        throw ContractError.limitExceeded("Raw literal root-axis depth limit 128")
    }

    private func fontGlyph(_ recipe: FontAtomRecipe, em: Double, atom: AtomClass, node: NotationNode) throws -> Box {
        guard metrics.selection?.recipeIDs.contains(recipe.id) == true, FontStyleContract.admits(recipe) else {
            throw unsupported(node, "Unknown or unselected finite font recipe")
        }
        if let gap = recipe.nativeGap { throw unsupported(node, "Finite font recipe native gap: " + gap.rawValue + " / " + recipe.id) }
        let m = try KaTeXMetrics.fontStyleCharacter(recipe)
        let face = KaTeXFace(fontFace: recipe.physicalFace)
        guard let prepared = metrics.glyph(recipe.physicalScalar, face: face) else {
            throw unsupported(node, "Finite font recipe has no exact prepared physical glyph")
        }
        var box = Box()
        box.width = (m.advance + m.italic) * em; box.height = m.height * em; box.depth = m.depth * em
        box.italic = m.italic * em; box.atom = atom; box.featureSkew = m.skew * em
        if recipe.correction == .textFamilyAdjacency && face == .mainItalic && atom == .ordinary {
            // Independently specified CM text-italic controls establish this family.
            // Pinned bundled fallback recipes in other physical families retain raw
            // correction; the requested alphabet alone is not same-family proof.
            box.correctionFamily = face; box.followingFamily = face
        }
        if prepared.inkWidth > 0 && prepared.inkHeight > 0 {
            box.ink = .init(minX: prepared.inkX * em, minY: prepared.inkY * em,
                maxX: (prepared.inkX + prepared.inkWidth) * em, maxY: (prepared.inkY + prepared.inkHeight) * em)
        }
        box.primitives = [.glyph(face, prepared.glyph, em, 0, 0, node.id)]
        box.isSymbol = true
        return box
    }
    @inline(never)
    func layoutSeparated_group(_ node: NotationNode, style: Style, nodes: [NodeID: NotationNode],
                                boxes: [NodeID: Box], textStyles: [NodeID: TextStyleIntent],
                                nameScopes: [NodeID: BuiltinNameScope], featureBudget: inout FeatureWorkBudget) throws -> Box {
        let id = node.id
        let em = nominal * style.multiplier
        func child(_ id: NodeID) throws -> Box {
            guard let value = boxes[id] else { throw ContractError.invalid("Missing child layout") }
            return value
        }
        var box: Box
        switch node.kind {
            case .group(let body):
                if accentText, case .accent(let command, _, _) = node.textIntent {
                    var descendants = [body], leaves: [NodeID] = []
                    while let next = descendants.popLast() {
                        guard let descendant = nodes[next] else { throw ContractError.invalid("Missing accent base") }
                        if case .leaf = descendant.textIntent { leaves.append(next) }
                        descendants.append(contentsOf: descendant.kind.children)
                    }
                    guard leaves.count == 1, let baseNode = nodes[leaves[0]],
                          case .leaf(.ordinary, _, let text) = baseNode.textIntent,
                          text.unicodeScalars.count == 1, let scalar = text.unicodeScalars.first,
                          scalar.value != 0x69, scalar.value != 0x6a,
                          try textFace(textStyles[leaves[0]], node: node) == .main else {
                        throw unsupported(node, "Text accent requires one regular non-dotless text character")
                    }
                    let kind: DecorationKind
                    switch command {
                    case .acute: kind = .acute
                    case .grave: kind = .grave
                    case .macron: kind = .bar
                    case .breve: kind = .breve
                    case .dot: kind = .dot
                    case .diaeresis: kind = .ddot
                    case .ring: kind = .mathring
                    case .caron: kind = .check
                    case .circumflex, .tilde, .cedilla, .doubleAcute, .circled:
                        throw unsupported(node, "Text accent needs its exact text-specific or below/full recipe")
                    }
                    let base = try child(body)
                    let recipe = try KaTeXFeatureMetrics.accent(kind, alphabet: nil)
                    guard let mark = metrics.glyph(recipe.scalar, face: recipe.face) else {
                        throw unsupported(node, "Exact text accent glyph is absent from the prepared closure")
                    }
                    try preflightCombination([base], additionalOperations: 1)
                    let m = recipe.metrics
                    let x = (base.width - m.advance * em) / 2 + base.featureSkew
                    let y = base.height - min(base.height, style.parameters.xHeight * em) + max(0, m.depth) * em
                    var result = Box(); result.width = base.width; result.add(base, x: 0, y: 0)
                    result.primitives.append(.glyph(recipe.face, mark.glyph, em, x, y, node.id))
                    result.height = max(base.height, y + max(0, m.height) * em)
                    if mark.inkWidth > 0 && mark.inkHeight > 0 {
                        let bounds = Ink(minX: x + mark.inkX * em, minY: y + mark.inkY * em,
                            maxX: x + (mark.inkX + mark.inkWidth) * em, maxY: y + (mark.inkY + mark.inkHeight) * em)
                        result.ink = result.ink.map { $0.union(bounds) } ?? bounds
                    }
                    box = result; break
                }
                if metrics.context.usesFeatureContract, node.decorationIntent != nil {
                    box = try decoration(node, base: child(body), style: style, scope: nameScopes[id] ?? .init(alphabet: nil), work: &featureBudget)
                    break
                }
                var value = try child(body); value.atom = .ordinary; value.italic = 0
                if metrics.context.usesFeatureContract { value.featureScriptAnchor = nil }
                value.isClasslessMiddle = false
                value.isSymbol = false
                if metrics.context.usesFontStyleContract {
                    if let fragments = value.fragments, fragments.count != 1 {
                        value.correctionFamily = nil; value.followingFamily = nil
                    }
                    value.fragments = nil
                }
                box = value
        default: throw ContractError.invalid("Unexpected separated layout node")
        }
        return box
    }

    @inline(never)
    func layoutSeparated_fraction(_ node: NotationNode, style: Style, nodes: [NodeID: NotationNode],
                                boxes: [NodeID: Box], textStyles: [NodeID: TextStyleIntent],
                                nameScopes: [NodeID: BuiltinNameScope]) throws -> Box {
        let id = node.id
        let em = nominal * style.multiplier
        func child(_ id: NodeID) throws -> Box {
            guard let value = boxes[id] else { throw ContractError.invalid("Missing child layout") }
            return value
        }
        var box: Box
        switch node.kind {
            case .fraction(let numerator, let denominator, _, let bar):
                let n = try child(numerator), d = try child(denominator), p = style.parameters
                if metrics.context.usesFeatureContract, node.generalizedFractionIntent != nil {
                    box = try featureFraction(node, numerator: n, denominator: d, style: style)
                    break
                }
                if metrics.context.usesEmptyFractionPolicy {
                    let plan = try EmptyFractionGeometry.plan(numerator: n, denominator: d, style: style,
                                                              nominal: nominal, bar: bar, node: node)
                    try preflightCombination([n, d], additionalOperations: plan.paintsRule ? 1 : 0)
                    box = plan.box(numerator: n, denominator: d, node: id)
                    break
                }
                if let actual = nodes[numerator] { try requireNonnegativeIntrinsic(n, node: actual) }
                if let actual = nodes[denominator] { try requireNonnegativeIntrinsic(d, node: actual) }
                try preflightCombination([n, d], additionalOperations: bar ? 1 : 0)
                let rule = bar ? p.rule * em : 0
                let clearance = p.rule * em * (style.level == 0 ? (bar ? 3 : 7) : (bar ? 1 : 3))
                var up = (style.level == 0 ? p.num1 : (bar ? p.num2 : p.num3)) * em
                var down = (style.level == 0 ? p.denom1 : p.denom2) * em
                if bar {
                    up = max(up, n.depth + p.axis * em + rule / 2 + clearance)
                    down = max(down, d.height - p.axis * em + rule / 2 + clearance)
                } else {
                    let adjustment = max(0, (clearance - (up - n.depth - d.height + down)) / 2)
                    up += adjustment; down += adjustment
                }
                let width = max(n.width, d.width), padding = 0.12 * (metrics.context.usesFontStyleContract ? em : nominal)
                var fraction = Box(); fraction.width = width + 2 * padding
                fraction.add(n, x: padding + (width - n.width) / 2, y: up)
                fraction.add(d, x: padding + (width - d.width) / 2, y: -down)
                if bar { fraction.addRule(x: padding, y: p.axis * em - rule / 2, width: width, height: rule, node: id) }
                box = fraction
        default: throw ContractError.invalid("Unexpected separated layout node")
        }
        return box
    }

    @inline(never)
    func layoutSeparated_radical(_ node: NotationNode, style: Style, nodes: [NodeID: NotationNode],
                                boxes: [NodeID: Box], textStyles: [NodeID: TextStyleIntent],
                                nameScopes: [NodeID: BuiltinNameScope]) throws -> Box {
        let id = node.id
        let em = nominal * style.multiplier
        func child(_ id: NodeID) throws -> Box {
            guard let value = boxes[id] else { throw ContractError.invalid("Missing child layout") }
            return value
        }
        var box: Box
        switch node.kind {
            case .radical(let radicand, let index):
                guard style.level < 2 || metrics.context.usesFontStyleContract else {
                    throw unsupported(node, "Roots in script styles are not implemented")
                }
                let inner = try child(radicand), p = style.parameters, theta = p.rule * em
                if let actual = nodes[radicand] { try requireNonnegativeIntrinsic(inner, node: actual) }
                if let index, let actual = nodes[index] {
                    try requireNonnegativeIntrinsic(child(index), node: actual)
                }
                let degreeForBudget = try index.map(child)
                try preflightCombination([inner] + [degreeForBudget].compactMap { $0 }, additionalOperations: 1)
                let phi = style.level == 0 ? p.xHeight * em : theta
                let innerHeight = inner.height == 0 ? p.xHeight * em : inner.height
                var clearance = theta + phi / 4
                let needed = innerHeight + inner.depth + clearance + theta
                let candidates: [(KaTeXFace, Double)] = [(.main, 1), (.size1, 1.2), (.size2, 1.8), (.size3, 2.4), (.size4, 3)]
                guard let shape = candidates.firstIndex(where: {
                    guard let m = KaTeXMetrics.character(0x221a, face: $0.0) else { return false }
                    return (m.height + m.depth) * em > needed
                }) else { throw unsupported(node, "Tall radical assembly above Size4 is not implemented") }
                let height = candidates[shape].1 * em, rule = 0.04 * em
                if height - rule > innerHeight + inner.depth + clearance {
                    clearance = (clearance + height - rule - innerHeight - inner.depth) / 2
                }
                let top = innerHeight + clearance + rule
                let advance = (shape == 0 ? 0.833 : 1.0) * em
                var radical = Box()
                radical.width = max(advance + inner.width, (shape == 0 ? 0.853 : 1.02) * em)
                radical.add(inner, x: advance, y: 0)
                let bounds = RadicalGeometry.ink(shape: shape, width: radical.width, em: em, top: top)
                radical.ink = radical.ink.map { $0.union(bounds) } ?? bounds
                radical.height = max(inner.height, top + rule) // extra rule kern in pinned sqrt.ts
                radical.depth = max(inner.depth, height - top)
                radical.primitives.append(.radical(shape, em, radical.width, 0, top, id))
                if let index {
                    // Port of KaTeX 0.19.0 sqrt.ts optional-index builder and
                    // katex.scss .sqrt > .katex-root (MIT; see upstream LICENSE).
                    // Degree metrics are already scaled to scriptscript by traversal.
                    // Use TeX body height/depth, never native ink or a screenshot offset.
                    let degree = try child(index)
                    let shift = 0.6 * (radical.height - radical.depth)
                    let leftKern = 5.0 / 18.0 * em
                    let rightKern = -10.0 / 18.0 * em
                    let bodyX = leftKern + degree.width + rightKern
                    var indexed = Box()
                    indexed.add(degree, x: leftKern, y: shift)
                    indexed.add(radical, x: bodyX, y: 0)
                    indexed.width = bodyX + radical.width
                    // Present-empty is still indexed: its zero-width degree retains
                    // both kerns, overhang and original node/source identities.
                    box = indexed
                } else {
                    box = radical
                }
        default: throw ContractError.invalid("Unexpected separated layout node")
        }
        return box
    }

    @inline(never)
    func layoutSeparated_scripts(_ node: NotationNode, style: Style, nodes: [NodeID: NotationNode],
                                boxes: [NodeID: Box], textStyles: [NodeID: TextStyleIntent],
                                nameScopes: [NodeID: BuiltinNameScope]) throws -> Box {
        let id = node.id
        let em = nominal * style.multiplier
        func child(_ id: NodeID) throws -> Box {
            guard let value = boxes[id] else { throw ContractError.invalid("Missing child layout") }
            return value
        }
        var box: Box
        switch node.kind {
            case .scripts(let baseID, let lower, let upper, let placement):
                let base = try child(baseID)
                let lo = try lower.map(child), hi = try upper.map(child)
                if let actual = nodes[baseID] { try requireNonnegativeIntrinsic(base, node: actual) }
                if let lower, let lo, let actual = nodes[lower] { try requireNonnegativeIntrinsic(lo, node: actual) }
                if let upper, let hi, let actual = nodes[upper] { try requireNonnegativeIntrinsic(hi, node: actual) }
                try preflightCombination([base] + [lo, hi].compactMap { $0 })
                guard let baseNode = nodes[baseID] else { throw ContractError.invalid("Missing script base") }
                if metrics.context.usesFeatureContract, let decoration = baseNode.decorationIntent,
                   decoration.kind.recipe == .brace, placement == .limits {
                    box = try braceLabel(node, base: base, lower: lo, upper: hi, kind: decoration.kind, style: style)
                    break
                }
                let useLimits: Bool
                if node.stackedAttachmentIntent != nil {
                    useLimits = true
                } else if metrics.context.usesOperatorDelimiterContract, let intent = typedOperator(baseNode, nodes: nodes) {
                    guard metrics.operatorSelection?.operatorIDs.contains(intent.definitionID) == true else {
                        throw unsupported(baseNode, "Unselected finite operator intent")
                    }
                    useLimits = intent.usesLimits(in: style.math)
                } else if let policy = operatorPolicy(baseNode, nodes: nodes) {
                    useLimits = placement == .limits || (placement == .operatorDefault && (policy == .always || (policy == .display && style.level == 0)))
                } else {
                    guard placement == .side else { throw unsupported(node, "Limits require a supported large operator") }
                    useLimits = false
                }
                if let attachment = node.stackedAttachmentIntent {
                    let shifted = attachment.command == .stackrel && FeatureContract.nucleus(of: baseID, nodes: nodes) == .character
                        ? shiftedOperator(base, style: style) : base
                    box = operatorLimits(base: shifted, lower: lo, upper: hi, style: style,
                                         suppressItalic: attachment.command != .stackrel)
                } else {
                    box = useLimits ? (metrics.context.usesOperatorDelimiterContract
                        ? operatorLimits(base: base, lower: lo, upper: hi, style: style)
                        : limits(base: base, lower: lo, upper: hi, style: style)) :
                        scripts(base: base, lower: lo, upper: hi, style: style, character: metrics.context.usesFeatureContract ? FeatureContract.nucleus(of: baseID, nodes: nodes) == .character || base.featureScriptAnchor != nil : isCharacter(baseID, nodes: nodes))
                }
        default: throw ContractError.invalid("Unexpected separated layout node")
        }
        return box
    }

    @inline(never)
    func layoutSeparated_largeOperator(_ node: NotationNode, style: Style, nodes: [NodeID: NotationNode],
                                boxes: [NodeID: Box], textStyles: [NodeID: TextStyleIntent],
                                nameScopes: [NodeID: BuiltinNameScope]) throws -> Box {
        let id = node.id
        let em = nominal * style.multiplier
        func child(_ id: NodeID) throws -> Box {
            guard let value = boxes[id] else { throw ContractError.invalid("Missing child layout") }
            return value
        }
        var box: Box
        switch node.kind {
            case .largeOperator(let symbolID, let text, _):
                if metrics.context.usesOperatorDelimiterContract, let intent = node.operatorIntent {
                    box = try symbolOperator(intent, style: style, node: node, nameScope: nameScopes[id] ?? .init(alphabet: nil))
                    break
                }
                guard symbolID == "sum", text == "∑" else { throw unsupported(node, "Only the sum large operator is implemented") }
                var sum = try glyph(0x2211, face: style.level == 0 ? .size2 : .size1, em: em, atom: .operator, node: node)
                let y = style.parameters.axis * em - (sum.height - sum.depth) / 2
                var shifted = Box(); shifted.width = sum.width; shifted.atom = .operator; shifted.italic = sum.italic
                shifted.add(sum, x: 0, y: y); sum = shifted; box = sum
        default: throw ContractError.invalid("Unexpected separated layout node")
        }
        return box
    }

    // Keep the large atom branch off the cooperative worker's main layout frame.
    @inline(never)
    func layoutAtom(_ node: NotationNode, style: Style, nodes: [NodeID: NotationNode],
                    textStyles: [NodeID: TextStyleIntent], nameScopes: [NodeID: BuiltinNameScope]) throws -> Box {
        let id = node.id
        let em = nominal * style.multiplier
        var box: Box
        switch node.kind {
            case .atom(let text, let role, let atomClass, let variant):
                if let textSpace, let leaf = node.textIntent?.leafContent {
                    box = try layoutTextLeaf(node, text: text, leaf: leaf, style: style, textStyles: textStyles, textSpace: textSpace)
                    break
                }
                if let relation = node.negatedRelationIntent {
                    guard request.profile == .rhoeTeXW24 || (request.profile == .rhoeTeXMacroSharedV14 || request.profile == .rhoeTeXMacroSharedV15) else {
                        throw unsupported(node, "Negated relation requires the exact new everyday profile")
                    }
                    let alphabet = nameScopes[id]?.alphabet
                    guard alphabet == nil || alphabet == .roman || alphabet == .normal else {
                        throw unsupported(node, "Negated relation physical alphabet recipe is not yet qualified")
                    }
                    switch relation.kind {
                    case .notEqual:
                        let base = try glyph(0x3D,face:.main,em:em,atom:.relation,node:node)
                        let mark = try glyph(0xE020,face:.main,em:em,atom:.relation,node:node)
                        box = try NegatedRelationGeometry.notEqual(base:base,mark:mark)
                    case .notElementOf:
                        let base = try glyph(0x2208,face:.main,em:em,atom:.relation,node:node)
                        let slash = try glyph(0x2F,face:.main,em:em,atom:.ordinary,node:node)
                        box = try NegatedRelationGeometry.notElementOf(membership:base,slash:slash,
                            oneMu:style.parameters.quad/18*em)
                    }
                    break
                }
                if metrics.context.usesOperatorDelimiterContract, let name = node.operatorNameAtom {
                    guard let recipe = OperatorDelimiterContract.glyphRecipe(id: name.glyphRecipeID) else {
                        throw unsupported(node, "Unknown finite operator-name glyph")
                    }
                    box = try selectedGlyph(recipe, em: em, atom: .ordinary, node: node)
                    break
                }
                if metrics.context.usesOperatorDelimiterContract, node.delimiterIntent != nil {
                    box = try delimiter(node, style: style, target: nil)
                    break
                }
                if metrics.context.usesFontStyleContract, let recipe = node.fontRecipe {
                    box = try fontGlyph(recipe, em: em, atom: atomClass, node: node)
                    break
                }
                if let intent = node.compatibilityFace {
                    let admitted = metrics.context.usesSymbolContract
                        ? metrics.context.admits(.init(text: text, role: role, atomClass: atomClass, variant: variant,
                            compatibilityFace: intent, coreText: node.coreText))
                        : metrics.context != .legacy && intent.admits(text: text, role: role, atomClass: atomClass, variant: variant)
                    guard admitted, text.unicodeScalars.count == 1,
                          let scalar = text.unicodeScalars.first else {
                        throw unsupported(node, "Explicit atom requires its admitted preparation stage and closed face tuple")
                    }
                    box = try glyph(scalar.value, face: KaTeXFace(intent: intent), em: em, atom: atomClass, node: node)
                    if metrics.context.usesFontStyleContract,
                       textItalicCapital(node.id, nodes: nodes, allowScripts: false) != nil {
                        box.correctionFamily = .mainItalic; box.followingFamily = .mainItalic
                    }
                    break
                }
                // The pinned ordinary angle delimiters are Main-Regular symbols.
                // Their source records predate compatibilityFace metadata; require
                // the exact selected recipe and prepared physical tuple here.
                if (request.profile == .rhoeTeXMacroSharedV13 || (request.profile == .rhoeTeXMacroSharedV14 || request.profile == .rhoeTeXMacroSharedV15)),
                   role == .symbol, variant == .normal, text.unicodeScalars.count == 1,
                   let scalar = text.unicodeScalars.first?.value, let recipe = node.origin.recipeID,
                   (scalar == 0x27E8 && atomClass == .open && [
                       "symbol:a17-ordinary-delimiter-437de0b3cc0e5a5f",
                       "symbol:a17-ordinary-delimiter-1f80fa4f229b632b"
                   ].contains(recipe)) ||
                   (scalar == 0x27E9 && atomClass == .close && [
                       "symbol:a17-ordinary-delimiter-7b52d298f1764e49",
                       "symbol:a17-ordinary-delimiter-f7cc043ee779acf0"
                   ].contains(recipe)) {
                    box = try operatorGlyph(scalar, face: .mainRegular, em: em, atom: atomClass, node: node)
                    break
                }
                guard role != .text, text.unicodeScalars.count == 1, let scalar = text.unicodeScalars.first,
                      (33...126).contains(scalar.value), variant == .normal || (role == .identifier && variant == .italic) else {
                    throw unsupported(node, "Only single ASCII mathematical atoms in normal/identifier italic are implemented")
                }
                box = try glyph(scalar.value, face: variant == .italic ? .mathItalic : .main,
                                em: em, atom: atomClass, node: node)
        default: throw ContractError.invalid("Expected atom layout node")
        }
        return box
    }

    // Text-only recipes do not consume stack for ordinary math atoms.
    @inline(never)
    func layoutTextLeaf(_ node: NotationNode, text: String, leaf: TextNodeIntent.LeafContent,
                        style: Style, textStyles: [NodeID: TextStyleIntent], textSpace: PreparedTextSpace) throws -> Box {
        let id = node.id
        let em = nominal * style.multiplier
        var box: Box
                    let face = try styledSpaces == nil ? KaTeXFace.main : textFace(textStyles[id], node: node)
                    switch leaf.kind {
                    case .space:
                        guard let selected = styledSpaces?.space(for: face.fontID) ?? (styledSpaces == nil ? textSpace : nil) else {
                            throw unsupported(node, "Styled text face has no observed blank in this closure")
                        }
                        box = Box(); box.width = selected.advanceEm * em; box.atom = .ordinary
                    case .ordinary:
                        if request.profile == .rhoeTeXMacroSharedV15,
                           let command = SharedTextUnicodeV15.accentCommand(for: text),
                           SharedTextUnicodeV15.precomposedScalar(text) == nil {
                            guard let styledSpaces, let first = text.unicodeScalars.first else {
                                throw unsupported(node, "Text accent requires a prepared face")
                            }
                            if command == .circled {
                                guard [.main, .mainBold].contains(face) else {
                                    throw unsupported(node, "Selected text face lacks the pinned circle glyph")
                                }
                                let base = try styledTextGlyph(first.value, face: face, em: em, node: node, resources: styledSpaces)
                                let circle = try styledTextGlyph(0x25ef, face: face, em: em, node: node, resources: styledSpaces)
                                try preflightCombination([base, circle], additionalOperations: 0)
                                var result = Box(); result.width = max(base.width, circle.width)
                                result.add(base, x: (result.width - base.width) / 2, y: 0)
                                result.add(circle, x: (result.width - circle.width) / 2, y: -0.2 * em)
                                box = result; break
                            }
                            guard let recipe = SharedTextUnicodeV15.kaTeXAccentRecipe(for: text) else {
                                throw unsupported(node, "No exact accent recipe")
                            }
                            let base = try styledTextGlyph(recipe.base, face: face, em: em, node: node, resources: styledSpaces)
                            let mark = try styledTextGlyph(recipe.accent, face: face, em: em, node: node, resources: styledSpaces)
                            try preflightCombination([base, mark], additionalOperations: 0)
                            let x = (base.width - mark.width) / 2 + base.featureSkew
                            let y = sharedTextAccentBaseline(placement: recipe.placement, baseHeight: base.height,
                                baseDepth: base.depth, accentDepth: mark.depth, xHeight: style.parameters.xHeight * em)
                            var result = Box(); result.width = base.width
                            result.add(base, x: 0, y: 0); result.add(mark, x: x, y: y)
                            box = result; break
                        }
                        let value: UInt32?
                        if text.unicodeScalars.count == 1 { value = text.unicodeScalars.first?.value }
                        else if request.profile == .rhoeTeXMacroSharedV15 { value = SharedTextUnicodeV15.precomposedScalar(text) }
                        else { value = nil }
                        guard let value, let scalar = UnicodeScalar(value) else {
                            throw unsupported(node, "Text token needs one selected Unicode scalar or admitted composition")
                        }
                        if (request.profile == .rhoeTeXMacroSharedV8 || (request.profile == .rhoeTeXMacroSharedV9 || (request.profile == .rhoeTeXMacroSharedV10 || (request.profile == .rhoeTeXMacroSharedV11 || (request.profile == .rhoeTeXMacroSharedV12 || (request.profile == .rhoeTeXMacroSharedV13 || (request.profile == .rhoeTeXMacroSharedV14 || request.profile == .rhoeTeXMacroSharedV15))))))),
                           let decomposed = (request.profile == .rhoeTeXMacroSharedV12 || (request.profile == .rhoeTeXMacroSharedV13 || (request.profile == .rhoeTeXMacroSharedV14 || request.profile == .rhoeTeXMacroSharedV15)))
                               ? (request.profile == .rhoeTeXMacroSharedV15 ? SharedTextUnicodeV15.kaTeXRecipe(for: scalar.value) : SharedTextUnicodeV12.kaTeXRecipe(for: scalar.value)).map({ (base: $0.base, accent: $0.accent) })
                               : request.profile == .rhoeTeXMacroSharedV11
                               ? SharedTextUnicodeV11.kaTeXRecipe(for: scalar.value)
                               : request.profile == .rhoeTeXMacroSharedV10
                                   ? SharedTextUnicodeV10.kaTeXRecipe(for: scalar.value)
                                   : request.profile == .rhoeTeXMacroSharedV9
                                       ? SharedTextUnicodeV9.kaTeXRecipe(for: scalar.value)
                                       : SharedTextUnicodeV8.kaTeXRecipe(for: scalar.value) {
                            guard [.main, .mainBold, .mainItalic, .mainBoldItalic].contains(face),
                                  let styledSpaces, (styledSpaces.sharedV8Accents || styledSpaces.sharedV9Accents) else {
                                throw unsupported(node, "Precomposed accent needs the selected measured roman text face")
                            }
                            let base = try styledTextGlyph(decomposed.base, face: face, em: em, node: node, resources: styledSpaces)
                            let accent = try styledTextGlyph(decomposed.accent, face: face, em: em, node: node, resources: styledSpaces)
                            try preflightCombination([base, accent], additionalOperations: 0)
                            let x = (base.width - accent.width) / 2 + base.featureSkew
                            let placement: SharedTextUnicodeV12.Placement = (request.profile == .rhoeTeXMacroSharedV12 || (request.profile == .rhoeTeXMacroSharedV13 || (request.profile == .rhoeTeXMacroSharedV14 || request.profile == .rhoeTeXMacroSharedV15))) ? (SharedTextUnicodeV12.kaTeXRecipe(for: scalar.value)?.placement ?? .above) : .above
                            let y = sharedTextAccentBaseline(placement: placement, baseHeight: base.height,
                                baseDepth: base.depth, accentDepth: accent.depth, xHeight: style.parameters.xHeight * em)
                            var result = Box(); result.width = base.width
                            result.add(base, x: 0, y: 0); result.add(accent, x: x, y: y)
                            box = result; break
                        }
                        if request.profile == .rhoeTeXMacroSharedV7,
                           let decomposed = SharedTextUnicodeV7.kaTeXRecipe(for: scalar.value) {
                            guard face == .main, let styledSpaces else {
                                throw unsupported(node, "Precomposed accent needs the selected regular KaTeX text face")
                            }
                            let base = try styledTextGlyph(decomposed.base, face: face, em: em, node: node, resources: styledSpaces)
                            let recipe = try KaTeXFeatureMetrics.accent(decomposed.accent, alphabet: nil)
                            guard let mark = metrics.glyph(recipe.scalar, face: recipe.face) else {
                                throw unsupported(node, "Exact precomposed text accent is absent from the prepared closure")
                            }
                            try preflightCombination([base], additionalOperations: 1)
                            let m = recipe.metrics
                            let x = (base.width - m.advance * em) / 2 + base.featureSkew
                            let y = base.height - min(base.height, style.parameters.xHeight * em) + max(0, m.depth) * em
                            var result = Box(); result.width = base.width; result.add(base, x: 0, y: 0)
                            result.primitives.append(.glyph(recipe.face, mark.glyph, em, x, y, node.id))
                            result.height = max(base.height, y + max(0, m.height) * em)
                            if mark.inkWidth > 0 && mark.inkHeight > 0 {
                                let bounds = Ink(minX: x + mark.inkX * em, minY: y + mark.inkY * em,
                                    maxX: x + (mark.inkX + mark.inkWidth) * em, maxY: y + (mark.inkY + mark.inkHeight) * em)
                                result.ink = result.ink.map { $0.union(bounds) } ?? bounds
                            }
                            box = result; break
                        }
                        guard (33...126).contains(scalar.value) || (unicodeText && scalar.value == 0x00a3)
                                || (request.profile == .rhoeTeXMacroSharedV15 && SharedTextUnicodeV15.symbolScalars.contains(scalar.value))
                                || ((request.profile == .rhoeTeXMacroSharedV11 || (request.profile == .rhoeTeXMacroSharedV12 || (request.profile == .rhoeTeXMacroSharedV13 || (request.profile == .rhoeTeXMacroSharedV14 || request.profile == .rhoeTeXMacroSharedV15)))) && SharedTextUnicodeV11.dotlessScalars.contains(scalar.value)) else {
                            throw unsupported(node, "Text glyph is outside the prepared ASCII slice")
                        }
                        if let styledSpaces {
                            let selectedFace: KaTeXFace = request.profile == .rhoeTeXMacroSharedV15 && SharedTextUnicodeV15.amsSymbols.contains(scalar.value) ? .ams : face
                            box = try styledTextGlyph(scalar.value, face: selectedFace, em: em, node: node, resources: styledSpaces)
                        } else {
                            box = try glyph(scalar.value, face: face, em: em, atom: .ordinary, node: node)
                        }
                    case .ligature: throw unsupported(node, "Text ligatures are not selected for this native slice")
                    }
        return box
    }

    func fontStyleRow(_ values: [Box], fallback: Style) throws -> Box {
        let fragments = values.flatMap { $0.fragments ?? [$0] }
        var children = fragments
        if children.count > 1 {
            for i in 0..<(children.count - 1) {
                if let family = children[i].correctionFamily, family == children[i + 1].followingFamily {
                    children[i].width -= children[i].italic
                    children[i].italic = 0
                }
            }
        }
        for i in children.indices where children[i].atom == .binary {
            if metrics.context.usesClasslessMiddlePolicy {
                let left = children[..<i].last(where: { !$0.isGlue })
                let right = children[(i+1)...].first(where: { !$0.isGlue })
                // A classless existing neighbor is not the list endpoint. It
                // blocks class lookup without triggering relation cancellation.
                let cancelLeft = left == nil || left.map { !$0.isClasslessMiddle &&
                    [.binary,.open,.relation,.operator,.punctuation].contains($0.atom) } == true
                let cancelRight = right == nil || right.map { !$0.isClasslessMiddle &&
                    [.relation,.close,.punctuation].contains($0.atom) } == true
                if cancelLeft || cancelRight { children[i].atom = .ordinary }
                continue
            }
            let left: AtomClass?
            let right: AtomClass?
            if metrics.context.usesOperatorDelimiterContract {
                left = children[..<i].last(where: { !$0.isGlue })?.atom
                right = children[(i+1)...].first(where: { !$0.isGlue })?.atom
            } else {
                left = i == 0 ? nil : children[i - 1].atom
                right = i + 1 == children.count ? nil : children[i + 1].atom
            }
            if left == nil || [.binary, .open, .relation, .operator, .punctuation].contains(left!) ||
                right == nil || [.relation, .close, .punctuation].contains(right!) { children[i].atom = .ordinary }
        }
        var row = Box()
        for i in children.indices {
            if i > 0 && !(metrics.context.usesOperatorDelimiterContract && children[i].isGlue) {
                let local = children[i].localStyle ?? fallback
                let previous = metrics.context.usesOperatorDelimiterContract ? children[..<i].last(where: { !$0.isGlue }) : children[i-1]
                if let previous, !previous.isClasslessMiddle, !children[i].isClasslessMiddle {
                    row.width += spacing(previous.atom,children[i].atom,tight:local.level >= 2,symbols:true)
                        * local.parameters.quad * nominal * local.multiplier
                }
            }
            row.add(children[i],x:row.width,y:0); row.width += children[i].width
        }
        row.fragments = fragments
        if fragments.count == 1, let only = fragments.first {
            row.featureSkew = only.featureSkew
            row.correctionFamily = only.correctionFamily; row.followingFamily = only.followingFamily
            row.isClasslessMiddle = only.isClasslessMiddle
            if metrics.context.usesOperatorDelimiterContract { row.isSymbol = only.isSymbol; row.italic = only.italic }
        }
        return row
    }

    private func styledTextGlyph(_ scalar: UInt32, face: KaTeXFace, em: Double, node: NotationNode,
                                 resources: PreparedStyledTextSpaces) throws -> Box {
        let dotlessAdvance = resources.sharedV11Dotless && face == .mainItalic ? SharedTextUnicodeV11.mainItalicPhysicalAdvance(for: scalar) : nil
        // The text profile measures the exact glyph advance separately from the pinned TeX metric.
        let physicalAdvance: Double? = request.profile == .rhoeTeXMacroSharedV15 && face == .main && scalar == 0x00b0 ? 0.5 : dotlessAdvance
        let metricScalar: UInt32 = dotlessAdvance == nil ? scalar : 77
        guard let raw = KaTeXMetrics.character(metricScalar, face: face),
              let measured = resources.glyph(scalar, for: face.fontID), measured.compatibilityMetricScalar == metricScalar,
              abs((physicalAdvance ?? raw.advance) - measured.advanceEm) <= (physicalAdvance == nil ? 0.0011 : 0.000001) else {
            throw unsupported(node, "No exact observed styled text glyph for \(face.rawValue)/\(scalar)")
        }
        // Pinned buildCommon.makeSymbol sets italic correction to zero in text mode.
        // In KaTeX HTML the metric fallback supplies vertical geometry, while
        // the browser lays out the actual font glyph at its physical advance.
        // Keep those planes separate for the explicit v11 dotless policy.
        var box = Box(); box.width = (physicalAdvance ?? raw.advance) * em; box.height = raw.height * em; box.depth = raw.depth * em
        box.italic = 0; box.atom = .ordinary; box.featureSkew = raw.skew * em
        if measured.inkWidth > 0 && measured.inkHeight > 0 {
            box.ink = .init(minX: measured.inkX * em, minY: measured.inkY * em,
                maxX: (measured.inkX + measured.inkWidth) * em, maxY: (measured.inkY + measured.inkHeight) * em)
        }
        box.primitives = [.glyph(face, measured.glyph, em, 0, 0, node.id)]; box.isSymbol = true
        return box
    }

    private func textFace(_ style: TextStyleIntent?, node: NotationNode) throws -> KaTeXFace {
        guard let style else { throw unsupported(node, "Missing selected text style") }
        if let inherited = style.inheritedMathFont {
            switch inherited {
            case .roman: return .main
            case .bold: return .mainBold
            case .textItalic: return .mainItalic
            case .sans: return .sansSerif
            case .sansItalic: return .sansSerifItalic
            case .typewriter: return .typewriter
            default: throw unsupported(node, "Inherited mathematical font has no prepared text face")
            }
        }
        let bold = style.weight == .bold, italic = style.shape == .italic
        switch style.family {
        case nil, .roman:
            return bold ? (italic ? .mainBoldItalic : .mainBold) : (italic ? .mainItalic : .main)
        case .sans:
            if bold && italic { throw unsupported(node, "Pinned sans bold-italic text face is unavailable") }
            return bold ? .sansSerifBold : italic ? .sansSerifItalic : .sansSerif
        case .monospace:
            guard !bold && !italic else { throw unsupported(node, "Pinned styled typewriter face is unavailable") }
            return .typewriter
        }
    }

    private func glyph(_ scalar: UInt32, face: KaTeXFace, em: Double, atom: AtomClass, node: NotationNode) throws -> Box {
        if let gap = KaTeXMetrics.preparationGap(scalar: scalar, face: face, context: metrics.context) {
            throw unsupported(node, gap)
        }
        guard let m = KaTeXMetrics.character(scalar, face: face), let prepared = metrics.glyph(scalar, face: face) else {
            throw unsupported(node, "No exact prepared glyph for \(face.rawValue)/\(scalar)")
        }
        var box = Box()
        box.width = (m.advance + m.italic) * em; box.height = m.height * em; box.depth = m.depth * em
        box.italic = m.italic * em; box.atom = atom; box.featureSkew = m.skew * em
        if prepared.inkWidth > 0 && prepared.inkHeight > 0 {
            box.ink = .init(minX: prepared.inkX * em, minY: prepared.inkY * em,
                maxX: (prepared.inkX + prepared.inkWidth) * em, maxY: (prepared.inkY + prepared.inkHeight) * em)
        }
        box.primitives = [.glyph(face, prepared.glyph, em, 0, 0, node.id)]
        box.isSymbol = true
        return box
    }

    private func scripts(base: Box, lower: Box?, upper: Box?, style: Style, character: Bool) -> Box {
        let em = nominal * style.multiplier, p = style.parameters
        var attachment = base
        if metrics.context.usesFeatureContract, let anchor = base.featureScriptAnchor {
            attachment.width = anchor.width; attachment.height = anchor.height
            attachment.depth = anchor.depth; attachment.italic = anchor.italic
        }
        var up = character ? 0 : base.height - style.sup.parameters.supDrop * nominal * style.sup.multiplier
        var down = character ? 0 : base.depth + style.sub.parameters.subDrop * nominal * style.sub.multiplier
        let minUp = (style.level == 0 && !style.cramped ? p.sup1 : (style.cramped ? p.sup3 : p.sup2)) * em
        if let upper { up = max(up, minUp, upper.depth + 0.25 * p.xHeight * em) }
        if let lower {
            down = upper == nil ? max(down, p.sub1 * em, lower.height - 0.8 * p.xHeight * em) : max(down, p.sub2 * em)
        }
        if let lower, let upper, up - upper.depth - lower.height + down < 4 * p.rule * em {
            down = 4 * p.rule * em - up + upper.depth + lower.height
            let psi = 0.8 * p.xHeight * em - up + upper.depth
            if psi > 0 { up += psi; down -= psi }
        }
        var box = Box(); box.atom = base.atom; box.add(base, x: 0, y: 0)
        var extra = 0.0
        if let lower {
            box.add(lower, x: attachment.width - attachment.italic, y: -down)
            extra = max(extra, lower.width - attachment.italic)
        }
        if let upper { box.add(upper, x: attachment.width, y: up); extra = max(extra, upper.width) }
        box.width = attachment.width + extra + 0.05 * nominal
        if metrics.context.usesFontStyleContract { box.followingFamily = base.followingFamily }
        return box
    }

    private func limits(base: Box, lower: Box?, upper: Box?, style: Style) -> Box {
        let em = nominal * style.multiplier, p = style.parameters
        let width = max(base.width, lower?.width ?? 0, upper?.width ?? 0)
        var box = Box(); box.width = width; box.atom = .operator
        box.add(base, x: (width - base.width) / 2, y: 0)
        if let upper {
            let gap = max(0.111 * em, 0.2 * em - upper.depth)
            box.add(upper, x: (width - upper.width + base.italic) / 2, y: base.height + gap + upper.depth)
            box.height += p.bigOp5 * em
        }
        if let lower {
            let gap = max(0.166 * em, p.bigOp4 * em - lower.height)
            box.add(lower, x: (width - lower.width - base.italic) / 2, y: -base.depth - gap - lower.height)
            box.depth += p.bigOp5 * em
        }
        return box
    }

    private func operatorPolicy(_ node: NotationNode, nodes: [NodeID: NotationNode]) -> LimitsPolicy? {
        var current = node
        for _ in 0..<128 {
            switch current.kind {
            case .largeOperator(_, _, let policy): return policy
            case .row(let ids) where metrics.context.usesFontStyleContract && current.atomClassOverride == nil:
                guard ids.count == 1, let id = ids.first, let next = nodes[id] else { return nil }
                current = next
            default: return nil
            }
        }
        return nil
    }
    private func isCharacter(_ id: NodeID, nodes: [NodeID: NotationNode]) -> Bool {
        var current = id
        for _ in 0..<128 {
            switch nodes[current]?.kind {
            case .atom: return true
            case .group(let child): current = child
            case .row(let children) where metrics.context.usesFontStyleContract:
                guard children.count == 1, let child = children.first else { return false }
                current = child
            default: return false
            }
        }
        return false
    }
    /// TeX collapses a single-character group, while an empty/multiple-node
    /// group remains a boundary. Only the measured finite mathit alias family
    /// participates. A following scripted character still has that family;
    /// a currently scripted character cannot enter make_ord's suppression path.
    private func textItalicCapital(_ id: NodeID, nodes: [NodeID: NotationNode], allowScripts: Bool) -> UInt32? {
        var current = id, unwrappedScript = false
        for _ in 0..<128 {
            guard let node = nodes[current] else { return nil }
            switch node.kind {
            case .group(let child): current = child
            case .row(let children):
                guard children.count == 1, let child = children.first else { return nil }
                current = child
            case .scripts(let base, _, _, _):
                guard allowScripts, !unwrappedScript else { return nil }
                unwrappedScript = true; current = base
            case .atom(let text, .identifier, .ordinary, .italic):
                guard node.compatibilityFace == .mainItalic, node.coreText == nil,
                      text.unicodeScalars.count == 1,
                      node.origin.expansions.contains(where: { expansion in
                          guard let definition = expansion.pinnedDefinition else { return false }
                          return definition.recipe == .mathItalicCapital && definition.compatibilityFace == .mainItalic
                              && definition.variant == .italic && definition.text.utf8.elementsEqual(text.utf8)
                      }) else { return nil }
                return text.unicodeScalars.first?.value
            default: return nil
            }
        }
        return nil
    }
    func unsupported(_ node: NotationNode, _ message: String) -> Unsupported {
        .init(message: message, spans: node.origin.spans)
    }
}

private func point(_ x: Double, _ y: Double) throws -> MathPoint {
    try .init(x: DrawingPoints(x), y: DrawingPoints(y))
}
private func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) throws -> MathRect {
    try .init(origin: point(x, y), width: DrawingPoints(width), height: DrawingPoints(height))
}

// Pinned spacingData.ts, with mu converted at the current mathematical style.
private func spacing(_ left: AtomClass, _ right: AtomClass, tight: Bool, symbols: Bool) -> Double {
    if tight {
        return ((left == .ordinary || left == .close || left == .inner) && right == .operator) ||
            (left == .operator && (right == .ordinary || right == .operator)) ? 3.0 / 18 : 0
    }
    switch left {
    case .ordinary, .close:
        switch right { case .operator, .inner: return 3.0 / 18; case .binary: return 4.0 / 18; case .relation: return 5.0 / 18; default: return 0 }
    case .operator:
        switch right { case .ordinary, .operator, .inner: return 3.0 / 18; case .relation: return 5.0 / 18; default: return 0 }
    case .binary: return [.ordinary, .operator, .open, .inner].contains(right) ? 4.0 / 18 : 0
    case .relation: return [.ordinary, .operator, .open, .inner].contains(right) ? 5.0 / 18 : 0
    case .open: return 0
    case .punctuation:
        if symbols && right == .relation { return 5.0 / 18 }
        return right == .binary ? 0 : 3.0 / 18
    case .inner:
        switch right { case .binary: return 4.0 / 18; case .relation: return 5.0 / 18; case .close: return 0; default: return 3.0 / 18 }
    }
}
