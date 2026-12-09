import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFixtureKit

@Test func e21FractionAssociationConservesFrozenObjectsAndHistoricalCardMaps() throws {
    let old = try FixtureLibrary.loadE19OpenTypeProfiles()
    let current = try FixtureLibrary.loadE21FractionProfiles()
    let binding = try AdmittedNativeBinding(.e21CompatibilityFractions)
    #expect(try InspectionEncoding.encode(current.snapshot) == InspectionEncoding.encode(old.snapshot))
    #expect(try InspectionEncoding.encode(current.outline) == InspectionEncoding.encode(old.outline))
    #expect(current.identity.catalogSHA256 == old.identity.catalogSHA256)
    #expect(current.identity.projectionSHA256 == old.identity.projectionSHA256)
    #expect(current.identity.admissionRevision != old.identity.admissionRevision)
    #expect(current.admission.implementationSHA == old.admission.implementationSHA)
    #expect(current.admission.operationCheckpointSHA == old.admission.operationCheckpointSHA)
    #expect(current.admission.nativeCards.count == old.admission.nativeCards.count + 1)
    for (key, value) in old.admission.nativeCards { #expect(current.admission.nativeCards[key] == value) }
    try current.validateNativeAssociation(binding)
    #expect(throws: (any Error).self) { try old.validateNativeAssociation(binding) }
    #expect(throws: (any Error).self) { try FixtureLibrary.loadE18Profiles().validateNativeAssociation(binding) }
    #expect(!binding.requiresSemanticProjection && binding.coreTarget == .convergenceW19)
    #expect(try binding.registrySnapshot().identity == binding.registry)
    let resources = try binding.validateAdmissionCard(binding.admissionCardData())
    #expect(resources.fonts.count == 19)
    for selection: AdmittedNativeSelection in [.e18Compatibility, .e18OpenTypeScripts, .e18OpenTypeFractions, .e19OpenTypeDelimiters] {
        let historical = try AdmittedNativeBinding(selection)
        #expect(historical.coreTarget == .candidate2025)
        #expect(historical.requiresSemanticProjection == (selection != .e18Compatibility))
    }
}

@Test func e21AdmittedBlankReadsActualF02AndRefusesForeignProducerAndProjection() throws {
    // Actual saved native donor; this test performs shared validation/B replay,
    // not another native layout/draw/PDF execution or consumer admission.
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let data = try Data(contentsOf: root.appendingPathComponent("Evidence/Admission/E21/F02/sources.jsonl"))
    let first = try JSONSerialization.jsonObject(with: Data(data.split(separator: 10).first!)) as! [String: Any]
    let executions = first["executions"] as! [[String: Any]]
    let binding = try AdmittedNativeBinding(.e21CompatibilityFractions)
    func admitted(_ raw: [String: Any]) throws -> AdmittedNativeExecutionEvidence {
        let original = try JSONDecoder().decode(NativeExecutionEvidence.self,
            from: JSONSerialization.data(withJSONObject: raw))
        return try AdmittedNativeExecutionEvidence(binding: binding, token: original.token,
            request: original.request, compilation: original.compilation, projection: .notRequired,
            preparation: original.preparation, layout: original.layout, drawing: original.drawing,
            cleanupDiagnostics: original.cleanupDiagnostics)
    }
    let actual = try admitted(executions[0])
    try actual.validate()
    #expect(!binding.requiresSemanticProjection)
    var changed = executions[0]
    var layout = changed["layout"] as! [String: Any]
    var laidOut = layout["laidOut"] as! [String: Any]
    var result = laidOut["_0"] as! [String: Any]
    var display = result["displayList"] as! [String: Any]
    display["producer"] = ["layoutEngine": ["revision": "W20.C.katex-layout.empty-fractions.v1"]]
    result["displayList"] = display; laidOut["_0"] = result; layout["laidOut"] = laidOut; changed["layout"] = layout
    #expect(throws: (any Error).self) { try admitted(changed) }
    #expect(throws: (any Error).self) {
        try AdmittedNativeExecutionEvidence(binding: AdmittedNativeBinding(.e18Compatibility),
            token: actual.token, request: actual.request, compilation: actual.compilation,
            projection: .notRequired, preparation: actual.preparation, layout: actual.layout,
            drawing: actual.drawing, cleanupDiagnostics: actual.cleanupDiagnostics)
    }
}
