import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathLayout

/// Finite new-lane blank authentication, independent of PDF decoding/paint
/// inspection. Public B replay authenticates source; C validates actual geometry.
/// Old compatibility and OpenType evidence policies do not call this helper.
package enum CompatibilityEmptyPaintEligibility {
    package static let revision = "W21.F.authenticated-empty-fraction.v2"
    package static let commonSourceRevision = "E24.W23.authenticated-empty-fraction.v1"
    package static let everydaySourceRevision = "E24.W24.authenticated-empty-fraction.v1"

    /// New source selection and producer, fresh public B compilation, exact whole
    /// document, and C's independently versioned W24 flat geometry proof.
    package static func permitsEverydaySource(_ result:LayoutResult, request:CompileRequest,
                                              expectedResources:FontClosure) throws -> Bool {
        guard result.request.profile == .rhoeTeXW24,
              result.request.resources == expectedResources, result.displayList.resources == expectedResources,
              result.displayList.producer == .layoutEngine(revision:KaTeXLayout.w24Revision) else {
            throw ContractError.invalid("W24 empty result profile/resource/producer differs")
        }
        let registry=try RegistrySnapshot.w24EverydaySource()
        guard request.registry == registry.identity,
              case .compiled(let actual) = try TeXCompiler(registry:registry).compile(request),
              try InspectionEncoding.encode(actual) == InspectionEncoding.encode(result.request.notation) else {
            throw ContractError.invalid("W24 empty result differs from fresh public source compilation")
        }
        return try KaTeXEmptyFractionValidation.permitsEverydaySource(result,expectedResources:expectedResources)
    }

    /// Exact Main9 replay and C's separately released flat proof. This is not a
    /// redirect of F02, a W24 proof, a current-token check or drawing admission.
    package static func permitsCommonSource(_ result:LayoutResult, request:CompileRequest,
                                            expectedResources:FontClosure) throws -> Bool {
        guard result.request.profile == .rhoeTeXW23,
              result.request.resources == expectedResources, result.displayList.resources == expectedResources,
              result.displayList.producer == .layoutEngine(revision:KaTeXLayout.w23Revision) else {
            throw ContractError.invalid("Main9 empty result profile/resource/producer differs")
        }
        let registry=try RegistrySnapshot.w23CommonSource()
        guard request.registry == registry.identity,
              case .compiled(let actual) = try TeXCompiler(registry:registry).compile(request),
              try InspectionEncoding.encode(actual) == InspectionEncoding.encode(result.request.notation) else {
            throw ContractError.invalid("Main9 empty result differs from fresh public source compilation")
        }
        return try KaTeXEmptyFractionValidation.permitsCommonSource(result,expectedResources:expectedResources)
    }

    package static func permits(_ result: LayoutResult, request: CompileRequest,
                               expectedResources: FontClosure) throws -> Bool {
        guard result.request.profile == .rhoeTeXFeaturesV7,
              result.request.resources == expectedResources,
              result.displayList.resources == expectedResources,
              result.displayList.producer == .layoutEngine(revision: "W20.C.katex-layout.empty-fractions.v2") else {
            throw ContractError.invalid("Empty fraction result profile/resource/producer mismatch")
        }
        // A label on a publicly constructed valid tree is not source authority.
        let registry = try RegistrySnapshot.featuresConvergenceDotless()
        guard request.registry == registry.identity,
              case .compiled(let actual) = try TeXCompiler(registry: registry).compile(request),
              try InspectionEncoding.encode(actual) == InspectionEncoding.encode(result.request.notation) else {
            throw ContractError.invalid("Empty fraction source does not match fresh public B compilation")
        }
        return try KaTeXEmptyFractionValidation.permits(result, expectedResources: expectedResources)
    }

    /// The caller supplies its current request/token and admitted card closure;
    /// saved execution values are never allowed to nominate those authorities.
    /// This overload proves source/layout eligibility only; drawing success,
    /// expected native size/overflow, binding/card and renderer are caller guards.
    package static func permits(_ execution: NativeExecutionEvidence,
                               currentToken: RequestToken, currentRequest: CompileRequest,
                               expectedResources: FontClosure) throws -> Bool {
        guard try InspectionEncoding.encode(execution.token) == InspectionEncoding.encode(currentToken),
              try InspectionEncoding.encode(execution.request) == InspectionEncoding.encode(currentRequest),
              case .completed(.compiled(let document)) = execution.compilation,
              case .prepared(let preparation) = execution.preparation,
              preparation.request.profile == .rhoeTeXFeaturesV7,
              preparation.request.resources == expectedResources,
              preparation.providerRevision == "W19.E.katex-provider.convergence.v1",
              case .laidOut(let result) = execution.layout,
              try InspectionEncoding.encode(result.request.notation) == InspectionEncoding.encode(document) else {
            throw ContractError.invalid("Empty fraction execution/current-source/preparation mismatch")
        }
        try execution.validate()
        return try permits(result, request: currentRequest, expectedResources: expectedResources)
    }
}
