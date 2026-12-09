import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

@Test func greek123AllSpellingsRetainFiniteWrapperFaceAndDefinitionOrigins() throws {
    let registry = try RegistrySnapshot.greek123()
    #expect(GreekCoverage.all.count == 123 && GreekCoverage.aliases.count == 25)
    for mode in [MathMode.inline, .display] {
        for entry in GreekCoverage.all { _ = try GreekCoverage.checked(entry, registry: registry, mode: mode) }
    }
    for source in ["\\varGammaX", "\\Alphafoo", "\\Thetasym", "\\varalpha", "\\ALPHA", "Ω", "ϰ", "\\mathit{Γ}", "\\mathrm{A}"] {
        try GreekCoverage.rejected(source, registry: registry, code: .unsupportedFeature)
    }
}

@Test func finiteAliasesBudgetEachInvocationAndEachUniqueDefinitionBeforePublishing() throws {
    let registry = try RegistrySnapshot.greek123()
    let source = "% 😀\nβ\\varGamma \t\\Alpha\\thetasym \\varGamma"
    let names = ["\\varGamma", "\\Alpha", "\\thetasym", "\\varGamma"]
    let definitionBytes = "\\mathit{\\Gamma}".utf8.count + "\\mathrm{A}".utf8.count + "\\vartheta".utf8.count
    let exactBytes = source.utf8.count + definitionBytes
    let req = try GreekCoverage.request(source, registry: registry,
        budgets: .init(sourceBytes: exactBytes, expansionSteps: 4))
    let compiler = TeXCompiler(registry: registry)
    let doc = try GreekCoverage.compile(req, registry: registry)
    #expect(doc.draft.sources == req.sources && doc.draft.sources.definitions.isEmpty)
    let expansions = doc.draft.nodes.flatMap { $0.origin.expansions }
    #expect(expansions.count == 4)
    var offset = 0
    let bytes = Data(source.utf8)
    for (actual, name) in zip(expansions, names) {
        let range = try #require(bytes.range(of: Data(name.utf8), in: offset..<bytes.count))
        #expect(actual.invocation == (try req.sources.primary.span(range)))
        #expect(try req.sources.primary.slice(actual.invocation) == name)
        #expect(actual.definition == nil && actual.pinnedDefinition != nil)
        offset = range.upperBound
    }
    try GreekCoverage.rejected(source, registry: registry, code: .resourceExhausted,
        budgets: .init(sourceBytes: exactBytes, expansionSteps: 3))
    try GreekCoverage.rejected(source, registry: registry, code: .resourceExhausted,
        budgets: .init(sourceBytes: exactBytes - 1, expansionSteps: 4))
    #expect(try InspectionEncoding.encode(compiler.compile(req)) == InspectionEncoding.encode(CompileOutcome.compiled(doc)))
    let repeatSource = "\\Alpha\\Alpha"
    _ = try GreekCoverage.compile(GreekCoverage.request(repeatSource, registry: registry,
        budgets: .init(sourceBytes: repeatSource.utf8.count + "\\mathrm{A}".utf8.count, expansionSteps: 2)), registry: registry)
    // A failed call never retains budget counters or a partial notation document.
    _ = try compiler.compile(GreekCoverage.request(source, registry: registry, budgets: .init(expansionSteps: 1)))
    #expect(try InspectionEncoding.encode(compiler.compile(req)) == InspectionEncoding.encode(CompileOutcome.compiled(doc)))
}

@Test func finiteAliasesRemainAtomicInsideExistingArgumentAndAttachmentWindows() throws {
    let registry = try RegistrySnapshot.greek123()
    for mode in [MathMode.inline, .display] {
        for source in ["\\varGamma_\\Alpha^\\thetasym", "\\frac\\varGamma\\Alpha", "\\sqrt\\varGamma", "\\sqrt[\\Alpha]{\\varGamma}",
                       "{\\varGamma}A\\AlphaΓ", "\\varGamma\\varGamma\\Alpha\\thetasym"] {
            let request = try GreekCoverage.request(source, registry: registry, mode: mode)
            let doc = try GreekCoverage.compile(request, registry: registry)
            let atoms = doc.draft.nodes.filter { if case .atom = $0.kind { true } else { false } }
            let pinned = doc.draft.nodes.flatMap { $0.origin.expansions }.compactMap(\.pinnedDefinition)
            #expect(!pinned.isEmpty)
            for definition in pinned {
                #expect(atoms.contains { node in
                    node.compatibilityFace == definition.compatibilityFace
                        && node.origin.expansions.contains { $0.pinnedDefinition == definition }
                })
            }
            _ = try GreekCoverage.core(doc, registry: registry)
        }
    }
}
