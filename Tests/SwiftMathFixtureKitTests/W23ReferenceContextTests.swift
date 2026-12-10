import Foundation
import Testing
import SwiftMathModel
import SwiftMathFixtureKit

private func referenceKey(epoch: UInt64 = 1, backend: LayoutProfile = .openTypeW24,
                          sourceProfile: SourceProfile = .katex0191) throws -> W23ReferenceRequestIdentity {
    let source = SourceDocument(key: .init(documentID: "W23.reference.guard", revision: 1), text: "x+y", profile: sourceProfile)
    let request = try CompileRequest(sources: .init(primary: source), registry: W24Contract.sourceRegistry, mode: .inline)
    return try .init(referenceContext: W23ReferenceContext.current(), request: request,
        token: .init(id: "current-reference-request", generation: 1), instanceID: "new-window-instance", fixtureID: "current-fixture",
        sourceEpoch: epoch, nativeProfile: backend, fontSizeCSSPixels: 20, dark: false)
}

@Test func w23ReferenceContextRejectsMixedPinOptionsAndSourceWithoutChangingOldDefaults() throws {
    let c = try W23ReferenceContext.current()
    #expect(c.sourceProfile == .katex0191 && c.katexVersion == "0.19.1")
    #expect(try JSONDecoder().decode(W23ReferenceContext.self, from: InspectionEncoding.encode(c)) == c)
    var object = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(c)) as? [String: Any])
    object["optionsSHA256"] = String(repeating: "0", count: 64)
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(W23ReferenceContext.self, from: JSONSerialization.data(withJSONObject: object))
    }
    #expect(throws: (any Error).self) { try referenceKey(sourceProfile: .katex019) }
    #expect(try FixtureCatalog.load().reference.version == "0.19.0")
}
