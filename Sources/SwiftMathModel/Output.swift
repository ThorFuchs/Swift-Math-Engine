import Foundation

package struct RequestToken: Codable, Hashable, Sendable {
    package let id: String
    package let generation: UInt64
    package init(id: String, generation: UInt64) { self.id = id; self.generation = generation }
}

package enum CoreTarget: String, Codable, Hashable, Sendable {
    case candidate2025 = "https://www.w3.org/TR/2025/CR-mathml-core-20250624/"
    /// Explicit finite W19 serialization policy, still based on the pinned Core snapshot.
    case convergenceW19 = "urn:rhoe:mathml-core:w19-finite:v1"
    /// Explicit broader output policy; never labelled strict MathML Core.
    /// Its permitted carriers and exact CSS require the separate W23 target review.
    case presentationW23 = "urn:rhoe:mathml-presentation:w23:v1"

    package var classification: MathMLTargetClassification {
        switch self {
        case .candidate2025, .convergenceW19: .core
        case .presentationW23: .presentation
        }
    }
}

package enum MathMLTargetClassification: String, Codable, Hashable, Sendable {
    case core = "MathMLCore"
    case presentation = "PresentationMathML"
}

package struct CoreExportBundle: Codable, Hashable, Sendable {
    package let notation: ValidatedNotationDocument
    package let coreSnapshot: CoreTarget
    package let markup: String
    package let css: String
    package let stylesheetRevision: String
    package let resourceDependencies: [FontResource]
    package let diagnostics: [Diagnostic]
    package init(notation: ValidatedNotationDocument, coreSnapshot: CoreTarget, markup: String,
                css: String, stylesheetRevision: String, resourceDependencies: [FontResource],
                diagnostics: [Diagnostic]) {
        self.notation = notation; self.coreSnapshot = coreSnapshot; self.markup = markup
        self.css = css; self.stylesheetRevision = stylesheetRevision
        self.resourceDependencies = resourceDependencies; self.diagnostics = diagnostics
    }
}
package enum CoreExportOutcome: Codable, Hashable, Sendable {
    case unavailable([Diagnostic])
    case exported(CoreExportBundle)
    case unsupported([Diagnostic])
    case failed([Diagnostic])
}
package enum NativeOutcome: Codable, Hashable, Sendable {
    case unavailable([Diagnostic])
    case notImplemented
    case unsupported([Diagnostic])
    case rejected([Diagnostic])
    case failed([Diagnostic])
    case laidOut(LayoutResult)
}
package enum ComparisonState: String, Codable, Hashable, Sendable {
    case notRun, notComparable, passed, mismatched, reviewRequired
}

/// Independent state dimensions; no engine implementation or automatic comparison policy.
package struct EngineObservation: Codable, Hashable, Sendable {
    package let token: RequestToken
    package let request: CompileRequest
    package let compile: CompileOutcome
    package let native: NativeOutcome
    package let core: CoreExportOutcome?
    package let comparison: ComparisonState
    package init(token: RequestToken, request: CompileRequest, compile: CompileOutcome,
                native: NativeOutcome, core: CoreExportOutcome?, comparison: ComparisonState) throws {
        guard !token.id.isEmpty else { throw ContractError.invalid("Empty request token") }
        let document: ValidatedNotationDocument?
        switch compile {
        case .notRun: document = nil
        case .compiled(let value):
            guard value.draft.sources == request.sources, value.draft.registry == request.registry,
                  value.draft.mode == request.mode, value.budgets == request.budgets else {
                throw ContractError.invalid("Compile result belongs to a different request")
            }
            guard case .compatibilityCompiler = value.draft.producer else {
                throw ContractError.invalid("A manual notation fixture is not source compilation")
            }
            document = value
        case .rejected(let diagnostics):
            guard diagnostics.contains(where: { $0.severity == .error }) else {
                throw ContractError.invalid("Source rejection requires an error diagnostic")
            }
            document = nil
        }
        if case .laidOut(let result) = native {
            guard result.request.notation == document else {
                throw ContractError.invalid("Native layout belongs to different notation")
            }
        }
        if case .exported(let bundle) = core {
            guard bundle.notation == document else { throw ContractError.invalid("Core export belongs to different notation") }
        }
        if comparison == .passed || comparison == .mismatched {
            guard case .laidOut(let result) = native,
                  case .layoutEngine = result.displayList.producer,
                  let document, case .compatibilityCompiler = document.draft.producer else {
                throw ContractError.invalid("A comparison verdict requires actual source/layout producers")
            }
        }
        self.token = token; self.request = request; self.compile = compile
        self.native = native; self.core = core; self.comparison = comparison
    }
    private enum CodingKeys: String, CodingKey { case token, request, compile, native, core, comparison }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(token: c.decode(RequestToken.self, forKey: .token),
                      request: c.decode(CompileRequest.self, forKey: .request),
                      compile: c.decode(CompileOutcome.self, forKey: .compile),
                      native: c.decode(NativeOutcome.self, forKey: .native),
                      core: c.decodeIfPresent(CoreExportOutcome.self, forKey: .core),
                      comparison: c.decode(ComparisonState.self, forKey: .comparison))
    }
}
