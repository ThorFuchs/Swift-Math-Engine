import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

@Test func injectedSixSymbolsMatchEnumeratedArithmeticScriptsAndIndexedCore() throws {
    let candidate = try RegistryCoverage.candidate()
    for id in ["g00-f02", "g00-f04", "g04-f07", "g00-f03", "g00-f05"] {
        _ = try RegistryCoverage.check(id, registry: candidate)
    }
}

@Test func candidateInjectionPreservesHistoricalRejectionsAndRegistryGuards() throws {
    let candidate = try RegistryCoverage.candidate()
    let historical = try RegistrySnapshot.firstSlice()
    for id in ["g00-f02", "g00-f04", "g04-f07"] {
        guard case .rejected(let errors) = try TeXCompiler().compile(RegistryCoverage.request(id, registry: historical)) else {
            Issue.record("Historical default broadened: \(id)"); continue
        }
        #expect(errors.first?.code == .unsupportedFeature)
    }
    for (id, code) in [("g15-f09", Diagnostic.Code.invalidSyntax), ("g15-f01", .unsupportedFeature)] {
        guard case .rejected(let errors) = try TeXCompiler(registry: candidate).compile(RegistryCoverage.request(id, registry: candidate)) else {
            Issue.record("Wrong candidate exclusion: \(id)"); continue
        }
        #expect(errors.first?.code == code)
    }
    let (input, notation, _) = try RegistryCoverage.check("g00-f02", registry: candidate)
    guard case .rejected(let errors) = try TeXCompiler(registry: historical).compile(input) else {
        Issue.record("Cross-registry compile succeeded"); return
    }
    #expect(errors.first?.code == .resourceMismatch)
    guard case .unsupported(let errors) = try CoreExporter(registry: historical).export(notation, target: .candidate2025) else {
        Issue.record("Cross-registry Core succeeded"); return
    }
    #expect(errors.first?.code == .resourceMismatch)
}

@Test func selectedRegistryRetainsIndependentCoverageAndHistoricalDefaults() throws {
    let selected = try RegistrySnapshot.selected()
    #expect(selected.identity.revision == "E05.six-symbols.v1")
    #expect(selected.identity.digest.hex == "b08902320b93f1f4376ba7c0406fcb785e3aad116bef8a586e45ca796122c298")
    for id in ["g00-f02", "g00-f04", "g04-f07", "g00-f03", "g00-f05"] {
        _ = try RegistryCoverage.check(id, registry: selected)
    }
    #expect(try TeXCompiler().registry.identity == RegistrySnapshot.firstSliceIdentity)
    #expect(try CoreExporter().registry.identity == RegistrySnapshot.firstSliceIdentity)
    #expect(try RegistryCoverage.digest(RegistrySnapshot.firstSliceManifestData()) ==
        "d65991d76f168c313a670f2437641e6a92e28249006a0ac6ee8b0377f9bbb4f7")
}

@Test func selectedScriptsPreserveDistinctUTF8UTF16CoordinatesAfterUnicodeComment() throws {
    let selected = try RegistrySnapshot.selected()
    let baseline = try RegistryCoverage.request("g00-f04", registry: selected)
    let prefix = "% 😀\n"
    let source = SourceDocument(key: .init(documentID: "g00-f04.trivia-control", revision: 2),
        text: prefix + baseline.sources.primary.text, profile: .katex019)
    let request = try CompileRequest(sources: .init(primary: source), registry: selected.identity,
        mode: baseline.mode, budgets: baseline.budgets)
    let manual = try RegistryCoverage.expected("g00-f04", request: baseline)
    let shifted = try manual.draft.nodes.map { node in
        NotationNode(id: node.id, kind: node.kind, origin: .init(spans: try node.origin.spans.map {
            try source.span(($0.start + prefix.utf8.count)..<($0.end + prefix.utf8.count))
        }))
    }
    let expected = try ValidatedNotationDocument(.init(sources: request.sources, registry: request.registry,
        mode: request.mode, producer: manual.draft.producer, root: manual.draft.root, nodes: shifted), budgets: request.budgets)
    guard case .compiled(let actual) = try TeXCompiler(registry: selected).compile(request) else {
        Issue.record("Unicode comment control rejected"); return
    }
    #expect(try RegistryCoverage.rooted(actual) == RegistryCoverage.rooted(expected))
    #expect(actual.draft.sources == request.sources)
    #expect(actual.draft.producer == .compatibilityCompiler(revision: TeXCompiler.revision))
    for node in actual.draft.nodes {
        let span = try #require(node.origin.spans.first)
        #expect(try source.utf16Range(span) == (span.start - 2)..<(span.end - 2))
        #expect(span.source == source.key && node.origin.expansions.isEmpty && node.origin.recipeID != nil)
    }
    guard case .exported(let core) = try CoreExporter(registry: selected).export(actual, target: .candidate2025) else {
        Issue.record("Unicode comment Core control rejected"); return
    }
    let xml = try XMLDocument(xmlString: core.markup)
    let annotation = try #require(xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue)
    #expect(annotation.utf8.elementsEqual(source.text.utf8))
}
