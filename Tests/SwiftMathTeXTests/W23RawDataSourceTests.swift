import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

private func rawSourceRequest(_ text: String, registry: RegistrySnapshot, mode: MathMode = .inline,
                              budgets: EngineBudgets = .init()) throws -> CompileRequest {
    try .init(sources: .init(primary: .init(key: .init(documentID: "B22.raw-source", revision: 1),
        text: text, profile: registry.manifest.sourceProfile)), registry: registry.identity, mode: mode, budgets: budgets)
}
private func rawSourceCompiled(_ outcome: CompileOutcome) throws -> ValidatedNotationDocument {
    guard case .compiled(let doc) = outcome else {
        throw ContractError.invalid("Expected real raw-pilot compiled source: " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
    }
    return doc
}








