import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

@Test func greek95AllSpellingsHaveIndependentExactSourceNotationAndCore() throws {
    let registry = try RegistrySnapshot.greek95()
    let entries = GreekCoverage.registered.filter { $0.batch != "G3" }
    #expect(entries.count == 95)
    for mode in [MathMode.inline, .display] {
        for entry in entries { _ = try GreekCoverage.checked(entry, registry: registry, mode: mode) }
    }
}

@Test func greek98AddsAllThreeExactAMSInputsWithoutInventingUnicodeKappa() throws {
    let registry = try RegistrySnapshot.greek98()
    #expect(GreekCoverage.registered.count == 98)
    for mode in [MathMode.inline, .display] {
        for entry in GreekCoverage.registered { _ = try GreekCoverage.checked(entry, registry: registry, mode: mode) }
    }
    try GreekCoverage.rejected("\\digamma", registry: .greek95(), code: .unsupportedFeature)
    try GreekCoverage.rejected("ϰ", registry: registry, code: .unsupportedFeature)
}

@Test func greekCompositionsKeepRootedAttachmentsAndExactUTF8Ranges() throws {
    let registry = try RegistrySnapshot.greek98()
    for mode in [MathMode.inline, .display] {
        for (source, labels) in [
            ("\\alpha\\betaαβ", ["α", "β", "α", "β"]),
            ("\\epsilon\\varepsilon\\phi\\varphi", ["ϵ", "ε", "ϕ", "φ"]),
            ("\\theta\\vartheta\\kappa\\varkappa\\sigma\\varsigma", ["θ", "ϑ", "κ", "ϰ", "σ", "ς"]),
            ("\\frac{\\alpha_β^\\Gamma}{\\sqrt[2]{\\digamma+\\varphi}}", ["α", "β", "Γ", "ϝ", "+", "φ", "2"]),
            ("% 😀\nβ{\\alpha}_\\Gamma", ["β", "α", "Γ"])
        ] {
            let req = try GreekCoverage.request(source, registry: registry, mode: mode)
            let doc = try GreekCoverage.compile(req, registry: registry)
            let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
            var stack = [doc.draft.root], visited = Set<NodeID>(), actual: [String] = []
            while let id = stack.popLast() {
                let node = try #require(nodes[id]); #expect(visited.insert(id).inserted)
                if case .atom(let text, _, _, _) = node.kind { actual.append(text) }
                stack.append(contentsOf: node.kind.children.reversed())
                for span in node.origin.spans { try req.sources.primary.validate(span) }
            }
            #expect(visited.count == nodes.count && actual == labels)
            let output = try GreekCoverage.core(doc, registry: registry)
            #expect(!output.markup.isEmpty)
            if source.hasPrefix("%") {
                for node in doc.draft.nodes {
                    for span in node.origin.spans {
                        // Supplementary comment contributes two extra UTF8 units;
                        // the preceding beta contributes one more after byte9.
                        #expect(try req.sources.primary.utf16Range(span).lowerBound == span.start - (span.start < 9 ? 2 : 3))
                    }
                }
            }
        }
    }
}

@Test func greekDoesNotAdmitCanonicalEquivalentsUnknownAlphabetsOrBadSyntax() throws {
    let registry = try RegistrySnapshot.greek98()
    for source in ["Ω", "ϰ", "𝛼", "ά", "α\u{301}", "\\ALPHA", "\\Gammax", "\\alphax", "\\mathit{Γ}", "\\mathrm{A}"] {
        try GreekCoverage.rejected(source, registry: registry, code: .unsupportedFeature)
    }
    for source in ["\\alpha^^β", "\\frac{α}", "\\sqrt[α", "{\\Gamma", "α^", "α_\\sqrtβ"] {
        try GreekCoverage.rejected(source, registry: registry, code: .invalidSyntax)
    }
    try GreekCoverage.rejected("αβ", registry: registry, code: .resourceExhausted, budgets: .init(tokens: 1))
    try GreekCoverage.rejected("αβ", registry: registry, code: .resourceExhausted, budgets: .init(nodes: 1))
    let entry = GreekCoverage.registered[0], compiler = TeXCompiler(registry: registry)
    let request = try GreekCoverage.request(entry.input, registry: registry)
    let before = try compiler.compile(request)
    _ = try compiler.compile(GreekCoverage.request("\\alpha^^β", registry: registry))
    _ = try compiler.compile(GreekCoverage.request("\\unknown", registry: registry))
    #expect(try InspectionEncoding.encode(compiler.compile(request)) == InspectionEncoding.encode(before))
}

@Test func greekCoreRetainsClosedScalarFaceAndRegistryGates() throws {
    let registry = try RegistrySnapshot.greek98()
    let req = try GreekCoverage.request("α", registry: registry)
    let origin = try NotationOrigin(spans: [req.sources.primary.span(0..<2)])
    let unadmitted = try ValidatedNotationDocument(.init(sources: req.sources, registry: req.registry, mode: req.mode,
        producer: .manualContractFixture(id: "B06.manual.Core.negative"), root: .init(rawValue: 71),
        nodes: [.init(id: .init(rawValue: 71), kind: .atom(text: "α", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin)]))
    guard case .unsupported(let errors) = try CoreExporter(registry: registry).export(unadmitted, target: .candidate2025) else {
        Issue.record("Unspecified Greek physical recipe was guessed"); return
    }
    #expect(errors.first?.code == .unsupportedFeature)
    let (_, notation, _) = try GreekCoverage.checked(GreekCoverage.registered[35], registry: registry, mode: .display)
    for old in [try RegistrySnapshot.firstSlice(), try .selected(), try .ordinaryASCII()] {
        guard case .rejected(let errors) = try TeXCompiler(registry: old).compile(req),
              case .unsupported(let coreErrors) = try CoreExporter(registry: old).export(notation, target: .candidate2025) else {
            Issue.record("Cross-registry Greek input accepted"); continue
        }
        #expect(errors.first?.code == .resourceMismatch && coreErrors.first?.code == .resourceMismatch)
        #expect(TeXCompiler(registry: old).producerRevision == TeXCompiler.revision)
        #expect(CoreExporter(registry: old).producerRevision == CoreExporter.revision)
        try GreekCoverage.rejected("\\alpha", registry: old, code: .unsupportedFeature)
    }
    #expect(TeXCompiler(registry: registry).producerRevision != TeXCompiler.revision)
    #expect(CoreExporter(registry: registry).producerRevision != CoreExporter.revision)
}
