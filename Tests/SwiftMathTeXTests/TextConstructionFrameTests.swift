import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
@testable import SwiftMathTeX

// Construction-only tests use the actual flat parser. No public text selection,
// validated document or output backend is activated by this test.
private func textConstructionParser(_ text: String) throws -> CompatibilityParser {
    let registry = try RegistrySnapshot.ordinaryASCII()
    let source = SourceDocument(key: .init(documentID: "text-construction", revision: 1),
                                text: text, profile: .katex019)
    let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .inline)
    return try CompatibilityParser(request: request, registry: registry,
        lexer: .init(bytes: Array(text.utf8), tokenBudget: request.budgets.tokens),
        compilerRevision: TeXCompiler.revision, fontRecipes: [:], textConstructionEnabled: true)
}

@Test func textConstructionRetainsActualOwnerAndEmbeddedMath() throws {
    let parser = try textConstructionParser(#"\text{speed $v$ is positive}"#)
    let root = try TeXParseMachine(parser).run()
    let owner = parser.builder.nodes[Int(root.rawValue)]
    guard case .scope(let command, _, _, _) = owner.textIntent,
          case .row(let children) = owner.kind else { Issue.record("Missing actual text owner"); return }
    #expect(command == .text)
    let nodes = children.map { parser.builder.nodes[Int($0.rawValue)] }
    #expect(nodes.contains { if case .mathTransition(delimiter: .dollar, _, _) = $0.textIntent { true } else { false } })
    let spaces = nodes.filter { if case .leaf(kind: .space, _, _) = $0.textIntent { true } else { false } }
    #expect(spaces.count == 3)
    #expect(spaces.allSatisfy { if case .leaf(_, _, let logical) = $0.textIntent { logical == "\u{00a0}" } else { false } })
    #expect(throws: ContractError.self) { try parser.builder.finalize(root: root, compilerRevision: TeXCompiler.revision) }
}

@Test func textConstructionUsesSameMathMachineAndRestoresNestedOptions() throws {
    let parser = try textConstructionParser(#"x + \text{ meters} = y"#)
    let root = try TeXParseMachine(parser).run()
    #expect(parser.cursor == parser.tokens.count)
    #expect(parser.builder.nodes.contains { if case .scope(command: .text, _, _, _) = $0.textIntent { true } else { false } })
    #expect(throws: ContractError.self) { try parser.builder.finalize(root: root, compilerRevision: TeXCompiler.revision) }
    let nested = try textConstructionParser(#"\textbf{a \emph{b}}"#)
    _ = try TeXParseMachine(nested).run()
    let scopes = nested.builder.nodes.compactMap { node -> (TextStyleCommand, TextStyleIntent)? in
        if case .scope(let command, _, _, let style) = node.textIntent { return (command, style) }
        return nil
    }
    #expect(scopes.contains { $0.0 == .bold && $0.1.weight == .bold })
    #expect(scopes.contains { $0.0 == .emphasis && $0.1.weight == .bold && $0.1.shape == .italic })
}
