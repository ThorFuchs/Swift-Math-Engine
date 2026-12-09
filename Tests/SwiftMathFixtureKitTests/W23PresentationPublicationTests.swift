import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML
import SwiftMathFixtureKit

private func presentationKey(_ text: String, epoch: UInt64 = 1,
                             backend: LayoutProfile = .openTypeW23) throws -> W23ReferenceRequestIdentity {
    let source = SourceDocument(key: .init(documentID: "E23.Presentation.guard", revision: 1), text: text, profile: .katex0191)
    let request = try CompileRequest(sources: .init(primary: source), registry: W23Contract.sourceRegistry, mode: .display)
    return try .init(referenceContext: .current(), request: request, token: .init(id: "actual-core-request", generation: 1),
        instanceID: "current-window", fixtureID: "current-fixture", sourceEpoch: epoch, nativeProfile: backend,
        fontSizeCSSPixels: 20, dark: false)
}

@Test func w23PresentationPublicationBindsActualSourceOutputAndRefusesStaleOrAlteredSerialization() throws {
    let text = #"\overlinesegment{x_i}+\underlinesegment{y^2}"#
    let key = try presentationKey(text), registry = try RegistrySnapshot.w23CommonSource()
    guard case .compiled(let document) = try TeXCompiler(registry: registry).compile(key.request) else {
        throw ContractError.invalid("Required real Presentation source did not compile")
    }
    let result = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(document, target: .presentationW23)
    guard case .exported(let bundle) = result else { throw ContractError.invalid("Required real Presentation did not export") }
    let publication = try W23PresentationPublication(identity: key, compilation: document, target: .presentationW23, outcome: result)
    try publication.validateCurrent(key)
    if let path = ProcessInfo.processInfo.environment["RHOE_E23_CONSUMER_EVIDENCE_DIR"] {
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try InspectionEncoding.encode(publication).write(to: directory.appendingPathComponent("actual-presentation-publication.json"), options: .withoutOverwriting)
    }
    #expect(try JSONDecoder().decode(W23PresentationPublication.self, from: InspectionEncoding.encode(publication)) == publication)
    for stale in [try presentationKey(text, epoch: 2), try presentationKey(text, backend: .rhoeTeXW23),
                  try presentationKey(text + " ")] {
        #expect(throws: (any Error).self) { try publication.validateCurrent(stale) }
    }
    let changedCSS = CoreExportBundle(notation: bundle.notation, coreSnapshot: bundle.coreSnapshot,
        markup: bundle.markup, css: bundle.css + " ", stylesheetRevision: bundle.stylesheetRevision,
        resourceDependencies: bundle.resourceDependencies, diagnostics: bundle.diagnostics)
    #expect(throws: (any Error).self) {
        try W23PresentationPublication(identity: key, compilation: document, target: .presentationW23, outcome: .exported(changedCSS))
    }
    #expect(throws: (any Error).self) {
        try W23PresentationPublication(identity: key, compilation: document, target: .candidate2025, outcome: result)
    }
    var object = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(publication)) as? [String: Any])
    object["outcomeSHA256"] = String(repeating: "0", count: 64)
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(W23PresentationPublication.self, from: JSONSerialization.data(withJSONObject: object))
    }
}
