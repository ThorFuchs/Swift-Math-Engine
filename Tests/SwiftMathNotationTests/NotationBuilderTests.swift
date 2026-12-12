import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation

@Test func builderCannotPublishMissingSharedOrUnreachableChildren() throws {
    let source = SourceDocument(key: .init(documentID: "builder", revision: 1), text: "x", profile: .katex019)
    let request = try CompileRequest(sources: .init(primary: source), registry: RegistrySnapshot.firstSliceIdentity, mode: .inline)
    let origin = try NotationOrigin(spans: [source.span(0..<1)])
    var builder = NotationBuilder(request: request)
    let atom = try builder.append(.atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin)
    #expect(throws: ContractError.self) { try builder.finalize(root: .init(rawValue: 999), compilerRevision: "test") }
    let shared = try builder.append(.row([atom, atom]), origin: origin)
    #expect(throws: ContractError.self) { try builder.finalize(root: shared, compilerRevision: "test") }
    #expect(throws: ContractError.self) { try builder.finalize(root: atom, compilerRevision: "test") }
}

@Test func builderEnforcesNodeBudgetAndOriginBeforePublication() throws {
    let source = SourceDocument(key: .init(documentID: "budget", revision: 1), text: "x", profile: .katex019)
    let request = try CompileRequest(sources: .init(primary: source), registry: RegistrySnapshot.firstSliceIdentity,
                                     mode: .inline, budgets: .init(nodes: 1))
    var builder = NotationBuilder(request: request)
    #expect(throws: ContractError.self) { try builder.append(.row([]), origin: .init(spans: [])) }
    let origin = try NotationOrigin(spans: [source.span(0..<1)])
    let root = try builder.append(.row([]), origin: origin)
    #expect(throws: ContractError.limitExceeded("nodes")) { try builder.append(.row([]), origin: origin) }
    #expect(try builder.finalize(root: root, compilerRevision: "test").budgets == request.budgets)
}
