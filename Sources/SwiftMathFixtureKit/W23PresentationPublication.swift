import Foundation
import SwiftMathModel

/// Public serialization selection, independent of native capability/admission.
/// A caller must explicitly select the new logical recipe when publishing or
/// validating it. Released report bytes and their default recipe stay frozen.
package enum PresentationPublicationPolicy: String, Codable, Hashable, Sendable {
    case released
    case structuralW25
    case structuralW26
}

/// A current-request serialization handoff, not browser, native or RC1 admission.
/// The common request identity is the same full key used by the reference lane;
/// no reference bootstrap is required or inferred by producing MathML.
package struct W23PresentationPublication: Codable, Hashable, Sendable {
    package static let policyRevision = "W23.M12.presentation.v3"
    package static let CSSDigest = "46f8991fea2db1b74fc9491d483f6943b3f5bf8999b13f645afc7cc329e3b20b"
    package static let everydayPolicyRevision = "W24.M13.presentation.v3"
    package static let everydayCSSDigest = "f2a89053b5e44837dae244f2c66257be95fc89f9e63cd7bd0120758ce07340c6"
    package static let structuralPolicyRevision = "W25.M.presentation.v1"
    package static let structuralCSSDigest = "196e348a652ffe96dd746b0ac8c4e1eda38f58567358893679412d0791cc3d5d"
    package static let structuralW26PolicyRevision = "W26.M.presentation.v1"
    package static let structuralW26CSSDigest = "20109080e2ff3684eae37ffde93567dc0d0210e40673ace84b75ec70751d2ca3"
    package let policy: PresentationPublicationPolicy
    package let identity: W23ReferenceRequestIdentity
    package let compilation: ValidatedNotationDocument
    package let target: CoreTarget
    package let outcome: CoreExportOutcome
    package let outcomeSHA256: SHA256Digest

    package init(identity: W23ReferenceRequestIdentity, compilation: ValidatedNotationDocument,
                target: CoreTarget, outcome: CoreExportOutcome,
                policy: PresentationPublicationPolicy = .released) throws {
        let everyday = compilation.draft.registry == (try W24Contract.sourceRegistry)
            && compilation.schemaVersion == W24Contract.notationSchemaVersion
            && compilation.draft.producer == .compatibilityCompiler(revision:W24Contract.compilerProducer)
        let common = compilation.draft.registry == (try W23Contract.sourceRegistry)
            && compilation.draft.producer == .compatibilityCompiler(revision:W23Contract.compilerProducer)
        guard target == .presentationW23, common || everyday else {
            throw ContractError.invalid("W23 Presentation requires the explicit target and actual common compiler")
        }
        guard policy == .released || everyday else {
            throw ContractError.invalid(policy == .structuralW25
                ? "W25 Presentation requires the exact retained W24 source tuple"
                : "W26 Presentation requires the exact retained W24 source tuple")
        }
        let producer = policy == .structuralW26 ? Self.structuralW26PolicyRevision
            : policy == .structuralW25 ? Self.structuralPolicyRevision
            : everyday ? Self.everydayPolicyRevision : Self.policyRevision
        let css = policy == .structuralW26 ? Self.structuralW26CSSDigest
            : policy == .structuralW25 ? Self.structuralCSSDigest
            : everyday ? Self.everydayCSSDigest : Self.CSSDigest
        _ = try EngineObservation(token: identity.token, request: identity.request,
            compile: .compiled(compilation), native: .notImplemented, core: outcome, comparison: .notRun)
        let diagnostics: [Diagnostic]
        switch outcome {
        case .exported(let bundle):
            guard bundle.coreSnapshot == target, bundle.coreSnapshot.classification == .presentation,
                  bundle.stylesheetRevision == producer,
                  NativeEvidenceDigest.bytes(Data(bundle.css.utf8)) == css,
                  bundle.resourceDependencies.isEmpty, !bundle.markup.isEmpty,
                  bundle.markup.utf8.count <= 8_388_608 else {
                throw ContractError.invalid("W23 Presentation output differs from the released target/CSS contract")
            }
            diagnostics = bundle.diagnostics
        case .unavailable(let errors), .unsupported(let errors), .failed(let errors):
            guard errors.contains(where: { $0.severity == .error }) else {
                throw ContractError.invalid("W23 Presentation non-export requires its actual error disposition")
            }
            diagnostics = errors
        }
        for diagnostic in diagnostics {
            guard diagnostic.backend == .core, diagnostic.sourceProfile == identity.request.sources.primary.profile else {
                throw ContractError.invalid("W23 Presentation diagnostic source/backend differs")
            }
            for span in diagnostic.spans { try identity.request.sources.primary.validate(span) }
        }
        self.identity = identity; self.compilation = compilation; self.target = target; self.outcome = outcome
        self.policy = policy
        outcomeSHA256 = try SHA256Digest(NativeEvidenceDigest.value(outcome))
    }

    /// Saved values are inspection evidence. A live store supplies its own key
    /// before publication, export or cache use; decoding never supplies a token.
    package func validateCurrent(_ current: W23ReferenceRequestIdentity,
                                policy: PresentationPublicationPolicy = .released) throws {
        guard identity == current, self.policy == policy else {
            throw ContractError.invalid("Stale Presentation request/epoch/backend or unselected logical policy")
        }
    }
    private enum CodingKeys: String, CodingKey { case identity, compilation, target, outcome, outcomeSHA256, policy }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(identity: c.decode(W23ReferenceRequestIdentity.self, forKey: .identity),
            compilation: c.decode(ValidatedNotationDocument.self, forKey: .compilation),
            target: c.decode(CoreTarget.self, forKey: .target), outcome: c.decode(CoreExportOutcome.self, forKey: .outcome),
            policy: c.decodeIfPresent(PresentationPublicationPolicy.self, forKey: .policy) ?? .released)
        guard try c.decode(SHA256Digest.self, forKey: .outcomeSHA256) == outcomeSHA256 else {
            throw ContractError.invalid("W23 Presentation saved outcome bytes differ")
        }
    }
    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(identity, forKey: .identity); try c.encode(compilation, forKey: .compilation)
        try c.encode(target, forKey: .target); try c.encode(outcome, forKey: .outcome)
        try c.encode(outcomeSHA256, forKey: .outcomeSHA256)
        // No new key in any historical released-policy wire.
        if policy != .released { try c.encode(policy, forKey: .policy) }
    }
}
