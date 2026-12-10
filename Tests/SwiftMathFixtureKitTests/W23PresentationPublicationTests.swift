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

