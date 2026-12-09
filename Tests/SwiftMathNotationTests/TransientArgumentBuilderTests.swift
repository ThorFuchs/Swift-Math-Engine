import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation

private func transientBuilder(_ nodes: Int) throws -> (NotationBuilder, NotationOrigin) {
    let source = SourceDocument(key: .init(documentID: "B17.builder-unit", revision: 1), text: "x", profile: .katex019)
    let request = try CompileRequest(sources: .init(primary: source), registry: RegistrySnapshot.firstSliceIdentity,
        mode: .inline, budgets: .init(nodes: nodes))
    return (NotationBuilder(request: request), try .init(spans: [source.span(0..<1)]))
}

@Test func transientArgumentsDiscardNodesWithoutRefundingSourceWork() throws {
    var (builder, origin) = try transientBuilder(2)
    _ = try builder.reserve(origin: origin)
    try builder.discardAppendedNodes(from: 0)
    let actual = try builder.append(.atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin)
    #expect(actual.rawValue == 0 && builder.nodes.count == 1)
    #expect(throws: ContractError.limitExceeded("nodes")) { try builder.append(.row([]), origin: origin) }
    #expect(try builder.finalize(root: actual, compilerRevision: "B17.builder-unit").draft.nodes.count == 1)
}

@Test func transientDiscardCannotLeaveDanglingRetainedOwnership() throws {
    var (builder, origin) = try transientBuilder(3)
    let root = try builder.append(.row([.init(rawValue: 1)]), origin: origin)
    _ = try builder.append(.atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin)
    #expect(throws: ContractError.self) { try builder.discardAppendedNodes(from: 1) }
    #expect(try builder.finalize(root: root, compilerRevision: "B17.builder-unit").draft.nodes.count == 2)
}
