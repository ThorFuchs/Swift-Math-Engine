import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation

/// A projection failure keeps its real attribution. An absent node ID remains
/// unknown; it is never guessed from a nearby source span.
package enum AdmittedNativeProjectionEvidence: Codable, Hashable, Sendable {
    case notRun
    case notRequired
    case projected(OpenTypeSemanticProjection)
    case unsupported(nodeID: NodeID?, diagnostics: [Diagnostic])
    case failed(nodeID: NodeID?, diagnostics: [Diagnostic])
}

/// Additive report evidence for explicit historical E18 selections only. Old
/// schema2/3 evidence semantics remain unchanged. This validates saved values;
/// current-token publication and physical owner lifetimes are runtime duties.
package struct AdmittedNativeExecutionEvidence: Codable, Hashable, Sendable {
    package let binding: AdmittedNativeBinding
    package let token: RequestToken
    package let request: CompileRequest
    package let compilation: CompilationAvailability
    package let projection: AdmittedNativeProjectionEvidence
    package let preparation: ResourcePreparationOutcome?
    package let layout: NativeOutcome?
    package let drawing: NativeDrawingEvidence
    package let cleanupDiagnostics: [Diagnostic]

    package init(binding: AdmittedNativeBinding, token: RequestToken, request: CompileRequest,
                compilation: CompilationAvailability, projection: AdmittedNativeProjectionEvidence,
                preparation: ResourcePreparationOutcome? = nil, layout: NativeOutcome? = nil,
                drawing: NativeDrawingEvidence = .notRun, cleanupDiagnostics: [Diagnostic] = []) throws {
        self.binding = binding; self.token = token; self.request = request
        self.compilation = compilation; self.projection = projection
        self.preparation = preparation; self.layout = layout; self.drawing = drawing
        self.cleanupDiagnostics = cleanupDiagnostics
        try validate()
    }

    package func validate() throws {
        guard binding == (try AdmittedNativeBinding(binding.selection)), request.registry == binding.registry,
              !token.id.isEmpty else { throw ContractError.invalid("Admitted execution binding/source/token mismatch") }
        for d in cleanupDiagnostics { try diagnostic(d) }
        guard case .completed(.compiled(let doc)) = compilation else {
            guard projection == .notRun, preparation == nil, layout == nil, drawing == .notRun else {
                throw ContractError.invalid("Admitted native stages without compiled source")
            }
            _ = try NativeExecutionEvidence(token: token, request: request, compilation: compilation,
                cleanupDiagnostics: cleanupDiagnostics)
            return
        }
        _ = try EngineObservation(token: token, request: request, compile: .compiled(doc),
            native: .notImplemented, core: nil, comparison: .notRun)
        guard doc.draft.producer == .compatibilityCompiler(revision: binding.compilerProducer) else {
            throw ContractError.invalid("Admitted execution source producer mismatch")
        }
        switch projection {
        case .notRun: throw ContractError.invalid("Compiled admitted source lacks projection disposition")
        case .notRequired:
            guard !binding.requiresSemanticProjection else { throw ContractError.invalid("OpenType projection was skipped") }
        case .projected(let p):
            guard binding.requiresSemanticProjection, p.document == doc,
                  p.profile == binding.profile, p.semanticMap == binding.semanticMap,
                  p.producer == binding.projectionProducer else { throw ContractError.invalid("Admitted projection tuple mismatch") }
            _ = try OpenTypeSemanticProjector().validate(p)
        case .unsupported(let nodeID, let diagnostics), .failed(let nodeID, let diagnostics):
            guard binding.requiresSemanticProjection, preparation == nil, layout == nil,
                  drawing == .notRun, diagnostics.contains(where: { $0.severity == .error }) else {
                throw ContractError.invalid("Projection failure must stop native stages with an actual error")
            }
            // Shape-valid spans and an existing node are insufficient: a real
            // but wrong child must not replace B's actual failing owner.
            do {
                _ = try OpenTypeSemanticProjector().project(doc, profile: binding.profile)
                throw ContractError.invalid("Reported projection failure recomputes successfully")
            } catch let actual as OpenTypeProjectionFailure {
                let owner = actual.nodeID.flatMap { id in doc.draft.nodes.first(where: { $0.id == id }) }
                guard actual.nodeID == nodeID, actual.nodeID == nil || owner != nil else {
                    throw ContractError.invalid("Projection failure owner differs from actual B result")
                }
                let expected = Diagnostic(code: actual.code, severity: .error, backend: .notation,
                    sourceProfile: request.sources.primary.profile, spans: owner?.origin.spans ?? [], message: actual.message)
                guard diagnostics == [expected] else { throw ContractError.invalid("Projection diagnostic differs from actual B result") }
                switch projection {
                case .unsupported:
                    guard actual.code == .unsupportedFeature else { throw ContractError.invalid("Projection failure was mislabelled unsupported") }
                case .failed:
                    guard actual.code != .unsupportedFeature else { throw ContractError.invalid("Unsupported projection was mislabelled failed") }
                default: break
                }
            }
            return
        }
        // Reuse the released preparation/layout/drawing/artifact validation.
        _ = try NativeExecutionEvidence(token: token, request: request, compilation: compilation,
            preparation: preparation, layout: layout, drawing: drawing, cleanupDiagnostics: cleanupDiagnostics)
        let resources = try binding.validateAdmissionCard(binding.admissionCardData())
        if case .prepared(let receipt) = preparation {
            guard receipt.request.profile == binding.profile, receipt.request.resources == resources,
                  receipt.providerRevision == binding.providerProducer else {
                throw ContractError.invalid("Admitted preparation/card mismatch")
            }
        }
        if case .laidOut(let result) = layout {
            guard result.request.profile == binding.profile, result.request.resources == resources,
                  result.request.notation == doc,
                  result.displayList.producer == .layoutEngine(revision: binding.layoutProducer) else {
                throw ContractError.invalid("Admitted layout/profile/producer mismatch")
            }
            if binding.selection == .e21CompatibilityFractions,
               result.displayList.operations.isEmpty {
                guard try CompatibilityEmptyPaintEligibility.permits(result, request: request,
                    expectedResources: resources) else {
                    throw ContractError.invalid("F empty paint is not authenticated by its actual source and geometry")
                }
            }
            if binding.selection == .e24CompatibilityEveryday,
               result.displayList.operations.isEmpty, case .drawn = drawing {
                guard try CompatibilityEmptyPaintEligibility.permitsEverydaySource(result,
                    request:request, expectedResources:resources) else {
                    throw ContractError.invalid("Everyday empty paint lacks its actual source and C flat proof")
                }
            }
        }
        if case .drawn(let artifact) = drawing {
            guard artifact.rendererRevision == binding.rendererProducer else { throw ContractError.invalid("Admitted renderer mismatch") }
        }
    }

    private func diagnostic(_ d: Diagnostic) throws {
        guard d.sourceProfile == request.sources.primary.profile else { throw ContractError.invalid("Admitted diagnostic source profile mismatch") }
        for span in d.spans {
            guard let source = ([request.sources.primary] + request.sources.definitions).first(where: { $0.key == span.source }) else {
                throw ContractError.invalid("Admitted diagnostic source mismatch")
            }
            try source.validate(span)
        }
    }
    private enum CodingKeys: String, CodingKey {
        case binding, token, request, compilation, projection, preparation, layout, drawing, cleanupDiagnostics
    }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(binding: c.decode(AdmittedNativeBinding.self, forKey: .binding),
            token: c.decode(RequestToken.self, forKey: .token), request: c.decode(CompileRequest.self, forKey: .request),
            compilation: c.decode(CompilationAvailability.self, forKey: .compilation),
            projection: c.decode(AdmittedNativeProjectionEvidence.self, forKey: .projection),
            preparation: c.decodeIfPresent(ResourcePreparationOutcome.self, forKey: .preparation),
            layout: c.decodeIfPresent(NativeOutcome.self, forKey: .layout),
            drawing: c.decode(NativeDrawingEvidence.self, forKey: .drawing),
            cleanupDiagnostics: c.decode([Diagnostic].self, forKey: .cleanupDiagnostics))
    }
}
