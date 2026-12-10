import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
@testable import SwiftMathNotation
import SwiftMathTeX

private func practicalCandidateRequest(_ text: String, mode: MathMode = .display,
                                       budgets: EngineBudgets = .init()) throws -> CompileRequest {
    try .init(sources: .init(primary: .init(key: .init(documentID: "W24.candidate.source", revision: 1),
        text: text, profile: W23Contract.sourceProfile)), registry: W23Contract.sourceRegistry,
        mode: mode, budgets: budgets)
}






