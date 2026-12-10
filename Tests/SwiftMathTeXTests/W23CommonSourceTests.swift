import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

private func commonRequest(_ text: String, registry: RegistrySnapshot, mode: MathMode = .display,
                           budgets: EngineBudgets = .init()) throws -> CompileRequest {
    try .init(sources: .init(primary: .init(key: .init(documentID: "B22.common", revision: 1),
        text: text, profile: registry.manifest.sourceProfile)), registry: registry.identity, mode: mode, budgets: budgets)
}
private func commonCompiled(_ outcome: CompileOutcome) throws -> ValidatedNotationDocument {
    guard case .compiled(let document) = outcome else {
        throw ContractError.invalid("B22 expected compiled common-source witness: " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
    }
    return document
}







