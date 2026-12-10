import Foundation
import RhoeMathModel

/// Opaque, non-Sendable C lifecycle gate shared by C's native owner and layouter.
/// Only package production code constructs/changes it. Layout cannot substitute a
/// caller-supplied validation closure or use a detached metrics snapshot as authority.
public final class OpenTypeRequestGate {
    public let closure: FontClosure
    public let ownerIdentity: UUID
    public let profile: LayoutProfile
    private let assertContext: () throws -> Void
    private let maximumRequests: Int
    private var tokens: Set<RequestToken> = []
    private var latestGeneration: [String: UInt64] = [:]
    private var current: LayoutRequest?
    private var currentToken: RequestToken?
    private var closed = false

    package init(closure: FontClosure, ownerIdentity: UUID, maximumRequests: Int,
                 profile: LayoutProfile = .openTypeO1, assertContext: @escaping () throws -> Void) throws {
        _ = try OpenTypeMathContract.layoutPolicy(for:profile)
        let selected: OpenTypeMathResourceIdentity
        if (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) { selected = try OpenTypeW26DotlessContract.resources }
        else if profile == .openTypeW25V4 { selected = try OpenTypeW26DecorationContract.resources }
        else if profile == .openTypeW25V3 { selected = try OpenTypeW26AccentContract.resources }
        else if profile == .openTypeW25V2 { selected = try OpenTypeW26Contract.resources }
        else if profile == .openTypeW25 { selected = try .stixW25() }
        else if profile == .openTypeW24 || profile == .openTypeMacroSymbolsV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroStructuresV1 || (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1))) { selected = try .stixW24() }
        else if profile == .openTypeW23 { selected = try .stixW23() }
        else { selected = try profile == .openTypeO3 ? .stixO3() : .stixO1() }
        guard (1...16_384).contains(maximumRequests), case .openTypeMath(let identity) = closure.resolution,
              (identity == selected || (identity.isCustom && profile == .openTypeMacroSharedV15)),
              closure.stage == .observed, closure.fonts == [identity.font] else {
            throw ContractError.invalid("Invalid bounded OpenType owner/resource gate")
        }
        self.closure = closure; self.maximumRequests = maximumRequests; self.assertContext = assertContext
        self.ownerIdentity = ownerIdentity
        self.profile = profile
        try assertContext()
    }

    package func begin(token: RequestToken, request: LayoutRequest) throws {
        try checkThread()
        guard !closed, current == nil else { throw ContractError.invalid("Closed/reentrant OpenType request") }
        let validSource: Bool
        if (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))) {
            let registry = try W24Contract.sourceRegistry
            validSource = request.notation.schemaVersion == (profile == .openTypeMacroSharedV15 ? MacroCompilationContract.sharedV15NotationSchemaVersion : (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15) ? MacroCompilationContract.sharedV14NotationSchemaVersion : (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15)) ? MacroCompilationContract.sharedV13NotationSchemaVersion : (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))) ? MacroCompilationContract.sharedV12NotationSchemaVersion : profile == .openTypeMacroSharedV11 ? MacroCompilationContract.sharedV11NotationSchemaVersion : profile == .openTypeMacroSharedV10 ? MacroCompilationContract.sharedV10NotationSchemaVersion : profile == .openTypeMacroSharedV9 ? MacroCompilationContract.sharedV9NotationSchemaVersion : profile == .openTypeMacroSharedV8 ? MacroCompilationContract.sharedV8NotationSchemaVersion : profile == .openTypeMacroSharedV7 ? MacroCompilationContract.sharedV7NotationSchemaVersion : profile == .openTypeMacroSharedV6 ? MacroCompilationContract.sharedV6NotationSchemaVersion : profile == .openTypeMacroSharedV5 ? MacroCompilationContract.sharedV5NotationSchemaVersion : profile == .openTypeMacroSharedV4 ? MacroCompilationContract.sharedV4NotationSchemaVersion : profile == .openTypeMacroSharedV3 ? MacroCompilationContract.sharedV3NotationSchemaVersion : profile == .openTypeMacroSharedV2 ? MacroCompilationContract.sharedV2NotationSchemaVersion : MacroCompilationContract.sharedNotationSchemaVersion)
                && request.notation.draft.atomContractRevision == FeatureContract.revision
                && request.notation.draft.registry == registry
                && request.notation.draft.sources.primary.profile == W24Contract.sourceProfile
                && request.notation.draft.producer == .compatibilityCompiler(revision: profile == .openTypeMacroSharedV15 ? MacroCompilationContract.sharedV15CompilerProducer : (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15) ? MacroCompilationContract.sharedV14CompilerProducer : (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15)) ? MacroCompilationContract.sharedV13CompilerProducer : (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))) ? MacroCompilationContract.sharedV12CompilerProducer : profile == .openTypeMacroSharedV11 ? MacroCompilationContract.sharedV11CompilerProducer : profile == .openTypeMacroSharedV10 ? MacroCompilationContract.sharedV10CompilerProducer : profile == .openTypeMacroSharedV9 ? MacroCompilationContract.sharedV9CompilerProducer : profile == .openTypeMacroSharedV8 ? MacroCompilationContract.sharedV8CompilerProducer : profile == .openTypeMacroSharedV7 ? MacroCompilationContract.sharedV7CompilerProducer : profile == .openTypeMacroSharedV6 ? MacroCompilationContract.sharedV6CompilerProducer : profile == .openTypeMacroSharedV5 ? MacroCompilationContract.sharedV5CompilerProducer : profile == .openTypeMacroSharedV4 ? MacroCompilationContract.sharedV4CompilerProducer : profile == .openTypeMacroSharedV3 ? MacroCompilationContract.sharedV3CompilerProducer : profile == .openTypeMacroSharedV2 ? MacroCompilationContract.sharedV2CompilerProducer : MacroCompilationContract.sharedCompilerProducer)
        } else if profile == .openTypeMacroSymbolsV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroStructuresV1 || (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1))) {
            let registry = try W24Contract.sourceRegistry
            let builtins = profile == .openTypeMacroBuiltinsV1
            let definitionsV2 = profile == .openTypeMacroDefinitionsV2 || builtins
            let definitions = profile == .openTypeMacroDefinitionsV1 || definitionsV2
            let extended = (profile == .openTypeMacroStructuresV2 || definitions)
            let structures = profile == .openTypeMacroStructuresV1
            let scripts = profile == .openTypeMacroScriptsV1
            validSource = request.notation.schemaVersion == (builtins ? MacroCompilationContract.builtinsNotationSchemaVersion : definitionsV2 ? MacroCompilationContract.definitionsV2NotationSchemaVersion : definitions ? MacroCompilationContract.definitionsNotationSchemaVersion : extended ? MacroCompilationContract.structuresV2NotationSchemaVersion : structures ? MacroCompilationContract.structuresNotationSchemaVersion : scripts ? MacroCompilationContract.scriptsNotationSchemaVersion : MacroCompilationContract.notationSchemaVersion)
                && request.notation.draft.atomContractRevision == FeatureContract.revision
                && request.notation.draft.registry == registry
                && request.notation.draft.sources.primary.profile == W24Contract.sourceProfile
                && request.notation.draft.producer == .compatibilityCompiler(revision: builtins ? MacroCompilationContract.builtinsCompilerProducer : definitionsV2 ? MacroCompilationContract.definitionsV2CompilerProducer : definitions ? MacroCompilationContract.definitionsCompilerProducer : extended ? MacroCompilationContract.structuresV2CompilerProducer : structures ? MacroCompilationContract.structuresCompilerProducer : scripts ? MacroCompilationContract.scriptsCompilerProducer : MacroCompilationContract.compilerProducer)
        } else if profile == .openTypeW24 || profile == .openTypeW25 || profile == .openTypeW25V2 || profile == .openTypeW25V3 || profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) {
            let registry = try W24Contract.sourceRegistry
            validSource = request.notation.schemaVersion == W24Contract.notationSchemaVersion
                && request.notation.draft.atomContractRevision == FeatureContract.revision
                && request.notation.draft.registry == registry
                && request.notation.draft.sources.primary.profile == W24Contract.sourceProfile
                && request.notation.draft.producer == .compatibilityCompiler(revision:W24Contract.compilerProducer)
        } else if profile == .openTypeW23 {
            let registry = try W23Contract.sourceRegistry
            validSource = request.notation.schemaVersion == FeatureContract.schemaVersion
                && request.notation.draft.registry == registry
                && request.notation.draft.sources.primary.profile == W23Contract.sourceProfile
                && request.notation.draft.producer == .compatibilityCompiler(revision:W23Contract.compilerProducer)
        } else {
            let registry = try OpenTypeMathContract.sourceRegistry
            validSource = request.notation.schemaVersion == 8
                && request.notation.draft.registry == registry
                && request.notation.draft.producer == .compatibilityCompiler(revision:"W16.B.TeX.features-dotless.v1")
        }
        guard !token.id.isEmpty, token.id.utf8.count <= 1024, !tokens.contains(token), tokens.count < maximumRequests,
              latestGeneration[token.id].map({ token.generation > $0 }) ?? true,
              request.profile == profile, request.resources == closure,
              request.nominalSize.value > 0, request.nominalSize.value <= 4096,
              validSource else {
            closed = true
            throw ContractError.invalid("OpenType token/request/budget/source/resource mismatch")
        }
        tokens.insert(token); latestGeneration[token.id] = token.generation
        current = request; currentToken = token
    }

    /// Text has its own live compiler authority. The legacy begin path above
    /// stays closed to text-schema documents and decoded inspection data.
    package func beginText(token: RequestToken, request: LayoutRequest,
                           compilation: AuthenticatedTextCompilation) throws {
        try checkThread()
        guard !closed, current == nil, profile == .openTypeW24,
              !token.id.isEmpty, token.id.utf8.count <= 1024, !tokens.contains(token), tokens.count < maximumRequests,
              latestGeneration[token.id].map({ token.generation > $0 }) ?? true,
              request.profile == profile, request.resources == closure,
              request.nominalSize.value > 0, request.nominalSize.value <= 4096,
              request.notation == compilation.notation,
              request.notation.draft.registry == (try W24Contract.sourceRegistry),
              ((compilation.request.selection == .inlineTextV1
                && request.notation.schemaVersion == TextCompilationContract.notationSchemaVersion
                && request.notation.draft.sources.primary.profile == .katex0191TextV1
                && request.notation.draft.producer == .compatibilityCompiler(revision: TextCompilationContract.compilerProducer))
               || (compilation.request.selection == .inlineTextV2
                && request.notation.schemaVersion == TextCompilationContract.unicodeNotationSchemaVersion
                && request.notation.draft.sources.primary.profile == .katex0191TextV2
                && request.notation.draft.producer == .compatibilityCompiler(revision: TextCompilationContract.unicodeCompilerProducer))) else {
            closed = true
            throw ContractError.invalid("OpenType text token/request/source/resource mismatch")
        }
        tokens.insert(token); latestGeneration[token.id] = token.generation
        current = request; currentToken = token
    }

    /// Separate V3 text-accent gate; earlier text gates stay frozen.
    package func beginAccentText(token: RequestToken, request: LayoutRequest,
                                 compilation: AuthenticatedTextCompilation) throws {
        try checkThread()
        guard !closed, current == nil, profile == .openTypeW24,
              !token.id.isEmpty, token.id.utf8.count <= 1024, !tokens.contains(token), tokens.count < maximumRequests,
              latestGeneration[token.id].map({ token.generation > $0 }) ?? true,
              request.profile == profile, request.resources == closure,
              request.nominalSize.value > 0, request.nominalSize.value <= 4096,
              request.notation == compilation.notation,
              request.notation.draft.registry == (try W24Contract.sourceRegistry),
              compilation.request.selection == .inlineTextV3,
              request.notation.schemaVersion == TextCompilationContract.accentNotationSchemaVersion,
              request.notation.draft.sources.primary.profile == .katex0191TextV3,
              request.notation.draft.producer == .compatibilityCompiler(revision: TextCompilationContract.accentCompilerProducer) else {
            closed = true
            throw ContractError.invalid("OpenType text-accent token/request/source/resource mismatch")
        }
        tokens.insert(token); latestGeneration[token.id] = token.generation
        current = request; currentToken = token
    }

    /// Independent V4 source gate; earlier source identities stay frozen.
    package func beginExpandedText(token: RequestToken, request: LayoutRequest,
                                 compilation: AuthenticatedTextCompilation) throws {
        try checkThread()
        guard !closed, current == nil, profile == .openTypeW24,
              !token.id.isEmpty, token.id.utf8.count <= 1024, !tokens.contains(token), tokens.count < maximumRequests,
              latestGeneration[token.id].map({ token.generation > $0 }) ?? true,
              request.profile == profile, request.resources == closure,
              request.nominalSize.value > 0, request.nominalSize.value <= 4096,
              request.notation == compilation.notation,
              request.notation.draft.registry == (try W24Contract.sourceRegistry),
              compilation.request.selection == .inlineTextV4,
              request.notation.schemaVersion == TextCompilationContract.expandedNotationSchemaVersion,
              request.notation.draft.sources.primary.profile == .katex0191TextV4,
              request.notation.draft.producer == .compatibilityCompiler(revision: TextCompilationContract.expandedCompilerProducer) else {
            closed = true
            throw ContractError.invalid("OpenType expanded-text token/request/source/resource mismatch")
        }
        tokens.insert(token); latestGeneration[token.id] = token.generation
        current = request; currentToken = token
    }

    package func end() throws {
        try checkThread()
        guard !closed, current != nil else { throw ContractError.invalid("OpenType request failed before completion") }
        current = nil; currentToken = nil
    }

    package func invalidate() throws {
        try checkThread(); current = nil; currentToken = nil; closed = true
    }

    public func validate(_ request: LayoutRequest) throws {
        try checkThread()
        guard !closed, let current, let currentToken, tokens.contains(currentToken), request == current else {
            throw ContractError.invalid("OpenType layout requires its exact active request/token")
        }
    }

    /// Binds newly prepared combined-font results to the current live token.
    public func validate(_ request: LayoutRequest, token: RequestToken) throws {
        try validate(request)
        guard currentToken == token else { throw ContractError.invalid("Stale OpenType request token") }
    }

    package func activeRequest() throws -> LayoutRequest {
        try checkThread()
        guard !closed, let current, let currentToken, tokens.contains(currentToken) else {
            throw ContractError.invalid("OpenType native access requires its active request/token")
        }
        return current
    }

    package func close() throws {
        try checkThread()
        guard current == nil else { throw ContractError.invalid("Cannot close active OpenType request") }
        currentToken = nil; closed = true
    }

    private func checkThread() throws {
        try assertContext()
    }
}
