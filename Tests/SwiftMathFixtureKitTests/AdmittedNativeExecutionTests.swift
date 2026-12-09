import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathFixtureKit

@Test func admittedExecutionPreservesRealProjectionUnsupportedAndRejectsForgedStages() throws {
    let binding = try AdmittedNativeBinding(.e18OpenTypeFractions)
    let registry = try binding.registrySnapshot()
    let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "E19.report.projection", revision: 1),
        text: #"\sqrt{x}"#, profile: .katex019)), registry: registry.identity, mode: .display)
    let outcome = try TeXCompiler(registry: registry).compile(request)
    guard case .compiled(let doc) = outcome else { Issue.record("Existing real source failed"); return }
    let failure: OpenTypeProjectionFailure
    do {
        _ = try OpenTypeSemanticProjector().project(doc, profile: binding.profile)
        Issue.record("Excluded sqrt projected"); return
    } catch let actual as OpenTypeProjectionFailure { failure = actual }
    let node = doc.draft.nodes.first { $0.id == failure.nodeID }
    let d = Diagnostic(code: failure.code, severity: .error, backend: .notation, sourceProfile: .katex019,
        spans: node?.origin.spans ?? [], message: failure.message)
    let projection = AdmittedNativeProjectionEvidence.unsupported(nodeID: failure.nodeID, diagnostics: [d])
    let token = RequestToken(id: "actual-contract-test", generation: 1)
    let good = try AdmittedNativeExecutionEvidence(binding: binding, token: token, request: request,
        compilation: .completed(outcome), projection: projection)
    #expect(good.preparation == nil && good.layout == nil && good.drawing == .notRun)
    #expect(try JSONDecoder().decode(AdmittedNativeExecutionEvidence.self, from: InspectionEncoding.encode(good)) == good)
    // Old evidence still refuses this new terminal route; its wire meaning is frozen.
    #expect(throws: (any Error).self) { try NativeExecutionEvidence(token: token, request: request, compilation: .completed(outcome)) }
    #expect(throws: (any Error).self) {
        try AdmittedNativeExecutionEvidence(binding: binding, token: token, request: request,
            compilation: .completed(outcome), projection: .notRequired)
    }
    #expect(throws: (any Error).self) {
        try AdmittedNativeExecutionEvidence(binding: binding, token: token, request: request,
            compilation: .completed(outcome), projection: .unsupported(nodeID: NodeID(rawValue: UInt32.max), diagnostics: [d]))
    }
    #expect(throws: (any Error).self) {
        try AdmittedNativeExecutionEvidence(binding: binding, token: token, request: request,
            compilation: .completed(outcome), projection: .unsupported(nodeID: failure.nodeID, diagnostics: []))
    }
    let otherRealNode = try #require(doc.draft.nodes.first { $0.id != failure.nodeID })
    #expect(throws: (any Error).self) {
        try AdmittedNativeExecutionEvidence(binding: binding, token: token, request: request,
            compilation: .completed(outcome), projection: .unsupported(nodeID: otherRealNode.id, diagnostics: [d]))
    }
    #expect(throws: (any Error).self) {
        try AdmittedNativeExecutionEvidence(binding: binding, token: token, request: request,
            compilation: .completed(outcome), projection: .failed(nodeID: failure.nodeID, diagnostics: [d]))
    }
    let changed = try CompileRequest(sources: .init(primary: .init(key: request.sources.primary.key,
        text: "x", profile: .katex019)), registry: registry.identity, mode: .display)
    #expect(throws: (any Error).self) {
        try AdmittedNativeExecutionEvidence(binding: binding, token: token, request: changed,
            compilation: .completed(outcome), projection: projection)
    }
    var object = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(good)) as? [String: Any])
    object["token"] = ["id": "", "generation": 1]
    #expect(throws: (any Error).self) { try JSONDecoder().decode(AdmittedNativeExecutionEvidence.self, from: JSONSerialization.data(withJSONObject: object)) }
}

@Test func admittedExecutionKeepsRealSourceRejectionSeparateFromProjection() throws {
    let binding = try AdmittedNativeBinding(.e18Compatibility), registry = try binding.registrySnapshot()
    let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "E19.report.source", revision: 1),
        text: #"\frac{"#, profile: .katex019)), registry: registry.identity, mode: .inline)
    let outcome = try TeXCompiler(registry: registry).compile(request)
    guard case .rejected = outcome else { Issue.record("Syntax negative compiled"); return }
    let token = RequestToken(id: "source-negative", generation: 2)
    let good = try AdmittedNativeExecutionEvidence(binding: binding, token: token, request: request,
        compilation: .completed(outcome), projection: .notRun)
    #expect(try JSONDecoder().decode(AdmittedNativeExecutionEvidence.self, from: InspectionEncoding.encode(good)) == good)
    #expect(throws: (any Error).self) {
        try AdmittedNativeExecutionEvidence(binding: binding, token: token, request: request,
            compilation: .completed(outcome), projection: .notRequired)
    }
}
