import Foundation

/// Literal sources retain full braced names; macro-bound sources retain actual token contributors.
public struct DisplayEnvironmentProvenance: Codable, Hashable, Sendable {
    public let beginCommand, beginName, endCommand, endName: SourceSpan
    public let alignmentPairArgument: NotationOrigin?
    /// A live macro compilation binds these source contributors to consumed tokens.
    public let macroBound: Bool?
    public init(beginCommand: SourceSpan, beginName: SourceSpan, endCommand: SourceSpan, endName: SourceSpan,
                alignmentPairArgument: NotationOrigin? = nil) {
        self.beginCommand = beginCommand; self.beginName = beginName
        self.endCommand = endCommand; self.endName = endName
        self.alignmentPairArgument = alignmentPairArgument; self.macroBound = nil
    }
    package init(beginCommand: SourceSpan, beginName: SourceSpan, endCommand: SourceSpan, endName: SourceSpan,
                 alignmentPairArgument: NotationOrigin?, macroBound: Bool) {
        self.beginCommand = beginCommand; self.beginName = beginName; self.endCommand = endCommand; self.endName = endName
        self.alignmentPairArgument = alignmentPairArgument; self.macroBound = macroBound
    }
}
extension TableContract {
    public static var displaySourceRegistry: RegistryIdentity {
        get throws { try .init(revision: "E18.features-display-dotless.v1", digest: SHA256Digest("f838c82d6e7e2e924f7c2999842649f0ff8e080ac16fc8cbcabcfc18e9a511b6")) }
    }
    public static var displaySourceRegistryV2: RegistryIdentity {
        get throws { try .init(revision:"E18.features-display-dotless.v2",digest:SHA256Digest("e727e3e79122373e1daedef5bb9d2d692b6dd5b096d7de9a1a1d602d51ee064a")) }
    }
    static func validateDisplay(_ intent: TableIntent, node: NotationNode, draft: NotationDraft, budgets: EngineBudgets, authenticatedMacro: Bool, spanWork: inout Int, expansionWork: inout Int) throws {
        guard intent.environment.isDisplayEnvironment else {
            guard intent.displayProvenance == nil, intent.ignoredDisplayBreaks.isEmpty else { throw ContractError.invalid("Legacy table prohibits new display metadata") }
            return
        }
        let selections = try [displaySourceRegistry, displaySourceRegistryV2, FeatureContract.convergenceSourceRegistry]
        let w23 = draft.registry == (try W23Contract.sourceRegistry)
            && draft.sources.primary.profile == W23Contract.sourceProfile
            && draft.producer == .compatibilityCompiler(revision: W23Contract.compilerProducer)
        let raw = draft.registry == (try RawDataContract.sourceRegistry)
            && draft.sources.primary.profile == RawDataContract.sourceProfile
            && draft.producer == .compatibilityCompiler(revision: RawDataContract.compilerProducer)
        let w24 = draft.registry == (try W24Contract.sourceRegistry)
            && draft.sources.primary.profile == W24Contract.sourceProfile
            && draft.producer == .compatibilityCompiler(revision: W24Contract.compilerProducer)
        let macroRegistry = try W24Contract.sourceRegistry
        let macroDisplay = authenticatedMacro && draft.registry == macroRegistry
            && draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.sharedV15CompilerProducer)
            && draft.sources.primary.profile == W24Contract.sourceProfile
        if intent.standaloneTag == true {
            guard macroDisplay, draft.atomContractRevision == FeatureContract.revision, draft.mode == .display, intent.environment == .equationStar,
                  intent.displayProvenance == nil, intent.authoredEnvironmentName == nil,
                  intent.ignoredDisplayBreaks.isEmpty, intent.rowTags.count == 1,
                  intent.rowTags[0].row == 0, case .explicit = intent.rowTags[0].kind else {
                throw ContractError.invalid("Standalone tag requires its authenticated display owner")
            }
            return
        }
        guard intent.standaloneTag == nil else { throw ContractError.invalid("Invalid standalone tag marker") }
        guard (selections.contains(draft.registry) || w23 || raw || w24 || macroDisplay), draft.atomContractRevision == FeatureContract.revision,
              draft.mode == .display, let p = intent.displayProvenance else {
            throw ContractError.invalid("Display environment requires exact new selection, original display mode and provenance")
        }
        let source = draft.sources.primary
        let spans = [p.beginCommand,p.beginName,p.endCommand,p.endName]
        let extraSpans = spans.count + (p.alignmentPairArgument?.spans.count ?? 0)
        let extraExpansions = p.alignmentPairArgument?.expansions.count ?? 0
        guard extraSpans <= budgets.tokens - spanWork, extraExpansions <= budgets.expansionSteps - expansionWork else {
            throw ContractError.limitExceeded("Display provenance aggregate work")
        }
        spanWork += extraSpans; expansionWork += extraExpansions
        if p.macroBound == true {
            guard macroDisplay, intent.ignoredDisplayBreaks.isEmpty,
                  spans.allSatisfy({ node.origin.spans.contains($0) }) else {
                throw ContractError.invalid("Macro display needs authenticated token contributors")
            }
            try draft.sources.validate(.init(spans: spans))
            if intent.environment == .alignatStar {
                guard let a = p.alignmentPairArgument, !a.spans.isEmpty,
                      a.spans.allSatisfy({ node.origin.spans.contains($0) }) else {
                    throw ContractError.invalid("Macro alignat needs its actual argument contributors")
                }
                try draft.sources.validate(a)
            } else if p.alignmentPairArgument != nil { throw ContractError.invalid("Unexpected alignment pair provenance") }
            return
        }
        guard p.macroBound == nil else { throw ContractError.invalid("Invalid display provenance marker") }
        for span in spans { try source.validate(span) }
        guard try source.slice(p.beginCommand) == "\\begin", try source.slice(p.endCommand) == "\\end",
              try source.slice(p.beginName) == "{" + intent.environment.rawValue + "}",
              try source.slice(p.endName) == "{" + intent.environment.rawValue + "}",
              p.beginCommand.end <= p.beginName.start, p.beginName.end <= p.endCommand.start,
              p.endCommand.end <= p.endName.start,
              node.origin.spans.contains(where: { $0.source == source.key && $0.start <= p.beginCommand.start && $0.end >= p.endName.end }) else {
            throw ContractError.invalid("Display environment original names/order/owner differ")
        }
        try validateIgnoredDisplayBreaks(intent, draft:draft, budgets:budgets, spanWork:&spanWork, expansionWork:&expansionWork)
        if intent.environment == .alignatStar {
            guard let a = p.alignmentPairArgument, !a.spans.isEmpty,
                  a.spans.count <= budgets.tokens, a.expansions.count <= budgets.expansionSteps,
                  a.spans.allSatisfy({ $0.source == source.key && $0.start >= p.beginName.end && $0.end <= p.endCommand.start }) else {
                throw ContractError.invalid("Alignat needs original bounded pair argument")
            }
            try draft.sources.validate(a)
        } else if p.alignmentPairArgument != nil { throw ContractError.invalid("Unexpected alignment pair provenance") }
    }
}
