import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

@Test func schema5AllFixedDelimiterCommandsAndTokensUseLogicalCore() throws {
    let registry = try OperatorCoverage.candidate(), compiler = TeXCompiler(registry: registry), exporter = CoreExporter(registry: registry)
    #expect(OperatorDelimiterContract.fixedCommands.count == 16 && OperatorDelimiterContract.delimiters.count == 53)
    for command in OperatorDelimiterContract.fixedCommands {
        for delimiter in OperatorDelimiterContract.delimiters {
            let source = command.spelling + " " + delimiter.input
            let request = try OperatorCoverage.request(source, registry)
            guard case .compiled(let document) = try compiler.compile(request),
                  case .exported(let core) = try exporter.export(document, target: .candidate2025) else {
                Issue.record("Fixed delimiter rejected: \(source)"); continue
            }
            let node = try #require(document.draft.nodes.first { $0.delimiterIntent != nil })
            #expect(node.delimiterIntent?.definitionID == delimiter.id)
            #expect(node.delimiterIntent?.atomClass == command.atomClass)
            let xml = try XMLDocument(xmlString: core.markup)
            if delimiter.logicalText.isEmpty {
                #expect(try xml.nodes(forXPath: "//*[local-name()='mspace'][@width='0em']").count == 1)
                #expect(try xml.nodes(forXPath: "//*[local-name()='mo']").isEmpty)
            } else {
                #expect(try xml.nodes(forXPath: "//*[local-name()='mo']").first?.stringValue == delimiter.logicalText)
            }
            for item in document.draft.nodes { try request.sources.validate(item.origin) }
        }
    }
}

@Test func schema5FencesPreserveNearestOwnershipAndGroupedMiddleVisibility() throws {
    let registry = try OperatorCoverage.candidate()
    for token in OperatorDelimiterContract.delimiters {
        for mode in [MathMode.inline, .display] {
            let source = "\\left " + token.input + " \\frac{a}{b}\\middle " + token.input + " x\\right."
            let document = try OperatorCoverage.compile(source, registry, mode)
            let owner = try #require(document.draft.nodes.first { $0.fenceIntent != nil })
            let metadata = try #require(owner.fenceIntent)
            #expect(owner.kind == .row([metadata.left, metadata.body, metadata.right]))
            for marker in document.draft.nodes.compactMap(\.delimiterIntent) {
                #expect(marker.size == .automatic(fence: owner.id, participatesInSizing: true))
            }
            let xml = try OperatorCoverage.xml(document, registry)
            #expect(try xml.nodes(forXPath: "//*[local-name()='mspace'][@data-null-policy='texNullSpace']").count == (token.logicalText.isEmpty ? 3 : 1))
        }
    }
    let source = "\\left(\\frac{a}{b}{\\middle|}\\left[\\middle|x\\right]\\middle|y\\right)"
    let doc = try OperatorCoverage.compile(source, registry)
    let fences = doc.draft.nodes.filter { $0.fenceIntent != nil }
    #expect(fences.count == 2)
    let middles = doc.draft.nodes.compactMap(\.delimiterIntent).filter { $0.side == .middle }
    #expect(middles.count == 3)
    #expect(middles.filter { if case .automatic(_, false) = $0.size { true } else { false } }.count == 1)
    _ = try OperatorCoverage.xml(doc, registry)
    #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
}

@Test func schema5DelimiterPrimitiveBoundariesAndFailureStateStayLocal() throws {
    let registry = try OperatorCoverage.candidate(), compiler = TeXCompiler(registry: registry)
    for source in ["\\left(x", "\\middle|", "\\right)", "\\left{(}x\\right)", "\\big{{(}}", "\\big{()}",
                   "\\big x", "\\left(x{\\right)}", "x^\\big(", "x^\\left(x\\right)"] {
        if case .rejected(let errors) = try compiler.compile(OperatorCoverage.request(source, registry)) {
            #expect(errors.map(\.code) == [.invalidSyntax], "\(source)")
        } else { Issue.record("Expected delimiter syntax rejection: \(source)") }
    }
    for source in ["\\big{(}", "\\left(\\right]", "\\left.\\right.", "\\left(\\left[\\right]\\right)",
                   "x^{\\left( a\\right)}", "\\left(\\mathrm{\\middle|}x\\right)"] {
        _ = try OperatorCoverage.compile(source, registry)
    }
    _ = try compiler.compile(OperatorCoverage.request("\\left(\\left[\\right]\\right)", registry, budgets: .init(nodes: 3)))
    guard case .compiled(let clean) = try compiler.compile(OperatorCoverage.request("\\left(a\\right)", registry)) else {
        throw ContractError.invalid("Fence state leaked after failure")
    }
    #expect(clean.draft.nodes.filter { $0.fenceIntent != nil }.count == 1)
}
