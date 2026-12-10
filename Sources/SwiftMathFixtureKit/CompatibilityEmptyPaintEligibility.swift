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
}
