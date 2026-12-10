import Foundation
import SwiftMathModel

/// Opaque, non-Sendable C lifecycle gate shared by C's native owner and layouter.
/// Only package production code constructs/changes it. Layout cannot substitute a
/// caller-supplied validation closure or use a detached metrics snapshot as authority.
package final class OpenTypeRequestGate {
    package let closure: FontClosure
    package let ownerIdentity: UUID
    package let profile: LayoutProfile
    private let assertContext: () throws -> Void
    private let maximumRequests: Int
    private var tokens: Set<RequestToken> = []
    private var latestGeneration: [String: UInt64] = [:]
    private var current: LayoutRequest?
    private var currentToken: RequestToken?
    private var closed = false

    package init(closure: FontClosure, ownerIdentity: UUID, maximumRequests: Int,
                 profile: LayoutProfile, assertContext: @escaping () throws -> Void) throws {
        _ = try OpenTypeMathContract.layoutPolicy(for:profile)
        guard case .openTypeMath(let closureIdentity) = closure.resolution else {
            throw ContractError.invalid("Invalid bounded OpenType owner/resource gate")
        }
        let selected = try OpenTypeMathResourceIdentity.selected(for: profile, face: closureIdentity.face)
        guard (1...16_384).contains(maximumRequests), case .openTypeMath(let identity) = closure.resolution,
              identity == selected, closure.stage == .observed, closure.fonts == [identity.font] else {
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
        if (profile == .openTypeMacroSharedV15) {
            let registry = try W24Contract.sourceRegistry
            // One grammar (ADR 0001): the standard compiler's tuple and the
            // macro compiler's tuple both name the expanded source.
            let schema = request.notation.schemaVersion, producer = request.notation.draft.producer
            validSource = ((schema == W24Contract.notationSchemaVersion && producer == .compatibilityCompiler(revision: W24Contract.compilerProducer))
                    || (schema == MacroCompilationContract.latestNotationSchemaVersion && producer == .compatibilityCompiler(revision: MacroCompilationContract.latestCompilerProducer)))
                && request.notation.draft.atomContractRevision == FeatureContract.revision
                && request.notation.draft.registry == registry
                && request.notation.draft.sources.primary.profile == W24Contract.sourceProfile
        } else {
            let registry = try W24Contract.sourceRegistry
            validSource = request.notation.schemaVersion == W24Contract.notationSchemaVersion
                && request.notation.draft.atomContractRevision == FeatureContract.revision
                && request.notation.draft.registry == registry
                && request.notation.draft.sources.primary.profile == W24Contract.sourceProfile
                && request.notation.draft.producer == .compatibilityCompiler(revision:W24Contract.compilerProducer)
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

    package func end() throws {
        try checkThread()
        guard !closed, current != nil else { throw ContractError.invalid("OpenType request failed before completion") }
        current = nil; currentToken = nil
    }

    package func invalidate() throws {
        try checkThread(); current = nil; currentToken = nil; closed = true
    }

    package func validate(_ request: LayoutRequest) throws {
        try checkThread()
        guard !closed, let current, let currentToken, tokens.contains(currentToken), request == current else {
            throw ContractError.invalid("OpenType layout requires its exact active request/token")
        }
    }

    /// Binds newly prepared combined-font results to the current live token.
    package func validate(_ request: LayoutRequest, token: RequestToken) throws {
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
