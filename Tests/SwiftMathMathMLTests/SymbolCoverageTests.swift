import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
@testable import SwiftMathMathML

@Test func mainSymbolsPreserveSourceTuplesAndExportIndependentNotation() throws {
    let registry = try RegistrySnapshot.symbolsMain()
    let additions = registry.manifest.symbols.filter { $0.id.hasPrefix("a07-s1-") }
    #expect(additions.count == 202) // E08 data membership, distinct from planning202.
    for declaration in additions {
        for mode in [MathMode.inline, .display] {
            let request = try GreekCoverage.request(declaration.input, registry: registry, mode: mode)
            let actual = try GreekCoverage.compile(request, registry: registry)
            #expect(actual.schemaVersion == 3)
            #expect(actual.draft.atomContractRevision == SymbolAtomContract.revision)
            #expect(actual.draft.producer == .compatibilityCompiler(revision: TeXCompiler.symbolsRevision))
            #expect(actual.draft.nodes.count == 1)
            let atom = try #require(actual.draft.nodes.first)
            let expectedKind = NotationKind.atom(text: declaration.text, role: declaration.role,
                atomClass: declaration.atomClass, variant: declaration.variant)
            #expect(atom.kind == expectedKind && atom.compatibilityFace == declaration.compatibilityFace)
            #expect(atom.coreText == declaration.coreText && atom.origin.expansions.isEmpty)
            #expect(atom.origin.spans == [try request.sources.primary.span(0..<declaration.input.utf8.count)])
            #expect(atom.origin.recipeID == "symbol:" + declaration.id)
            // Independent direct-notation input, deliberately nonparser IDs.
            let id = NodeID(rawValue: 7001)
            let manual = try ValidatedNotationDocument(.init(sources: request.sources, registry: request.registry,
                mode: mode, producer: .manualContractFixture(id: "B07.Main.independent"), root: id,
                nodes: [.init(id: id, kind: expectedKind, origin: atom.origin,
                    compatibilityFace: declaration.compatibilityFace, coreText: declaration.coreText)],
                atomContractRevision: SymbolAtomContract.revision))
            for document in [actual, manual] {
                let output = try GreekCoverage.core(document, registry: registry)
                #expect(output.stylesheetRevision == CoreExporter.symbolsRevision)
                #expect(output.notation == document && output.css.isEmpty && output.resourceDependencies.isEmpty)
                let xml = try XMLDocument(xmlString: output.markup)
                let mo = try #require(xml.nodes(forXPath: "//*[local-name()='mo']").first as? XMLElement)
                #expect(mo.stringValue?.utf8.elementsEqual(declaration.text.utf8) == true)
                #expect(mo.sm02Attribute(forName: "data-atom-class")?.stringValue == declaration.atomClass.rawValue)
                #expect(mo.sm02Attribute(forName: "lspace")?.stringValue == "0em")
                #expect(mo.sm02Attribute(forName: "rspace")?.stringValue == "0em")
                #expect(mo.sm02Attribute(forName: "stretchy")?.stringValue == "false")
                #expect(mo.sm02Attribute(forName: "largeop")?.stringValue == "false")
                #expect(mo.sm02Attribute(forName: "movablelimits")?.stringValue == "false")
            }
            #expect(try JSONDecoder().decode(ValidatedNotationDocument.self,
                from: InspectionEncoding.encode(actual)) == actual)
        }
    }
}

@Test func sourceClassSpacingAndUnaryCancellationSurviveCoreScriptAttachment() throws {
    let registry = try RegistrySnapshot.symbolsMain()
    // Independent TeX math-list examples: unary, binary, relational, punctuation,
    // braced ordinary groups, script-base classes and tight script lists.
    let cases: [(String, [Int], [String])] = [
        ("-x", [], ["ordinary"]), ("x-", [], ["ordinary"]),
        ("x-y", [4, 4], ["binary"]), ("x-=y", [5, 5], ["ordinary", "relation"]),
        ("x,y", [3], ["punctuation"]), ("x;y", [3], ["punctuation"]),
        ("x\\leq y", [5, 5], ["relation"]),
        ("x{-}y", [], ["ordinary"]), ("x\\times^2 y", [4, 4], ["binary"]),
        ("x^{y-z}", [], ["binary"]), ("x^{y=z}", [], ["relation"]),
        ("x^{y\\sum z}", [3, 3], [])
    ]
    for (source, spaces, classes) in cases {
        let document = try GreekCoverage.compile(GreekCoverage.request(source, registry: registry), registry: registry)
        let xml = try XMLDocument(xmlString: GreekCoverage.core(document, registry: registry).markup)
        let gaps = try xml.nodes(forXPath: "//*[local-name()='mspace']").compactMap {
            ($0 as? XMLElement)?.sm02Attribute(forName: "data-tex-mu")?.stringValue.flatMap(Int.init)
        }
        #expect(gaps == spaces, "source: \(source)")
        let actualClasses = try xml.nodes(forXPath: "//*[local-name()='mo' and @data-effective-atom-class]").compactMap {
            ($0 as? XMLElement)?.sm02Attribute(forName: "data-effective-atom-class")?.stringValue
        }
        #expect(actualClasses == classes, "source: \(source)")
    }
    #expect(CoreMathList.effectiveClasses([.binary, .ordinary, .binary, .close]) == [.ordinary, .ordinary, .ordinary, .close])
    #expect(CoreMathList.effectiveClasses([.ordinary, .binary, .binary, .ordinary]) == [.ordinary, .binary, .ordinary, .ordinary])
}

@Test func symbolContextRetainsArgumentBoundariesAndFailureCategories() throws {
    let registry = try RegistrySnapshot.symbolsMain()
    for source in ["\\frac\\times2", "\\sqrt\\times", "x^\\leq", "\\sqrt[2]\\times", "\\And"] {
        _ = try GreekCoverage.compile(GreekCoverage.request(source, registry: registry), registry: registry)
    }
    for source in ["\\times^", "x^2^3", "\\frac\\times", "\\sqrt[2", "\\sqrt[2]\\sqrt{x}"] {
        try GreekCoverage.rejected(source, registry: registry, code: .invalidSyntax)
    }
    for source in ["\\timesx", "\\@not", "\\not=", "\\text{x}", "\\begin{matrix}x\\end{matrix}", "Ω", "≤\u{338}"] {
        try GreekCoverage.rejected(source, registry: registry, code: .unsupportedFeature)
    }
    try GreekCoverage.rejected("\u{e000}", registry: registry, code: .invalidSyntax)
    try GreekCoverage.rejected("x\\times y", registry: registry, code: .resourceExhausted, budgets: .init(tokens: 1))
    let request = try GreekCoverage.request("x\\times y", registry: registry)
    let compiler = TeXCompiler(registry: registry)
    let first = try InspectionEncoding.encode(compiler.compile(request))
    _ = try compiler.compile(GreekCoverage.request("\\times^", registry: registry))
    #expect(try InspectionEncoding.encode(compiler.compile(request)) == first)
    let document = try GreekCoverage.compile(request, registry: registry)
    guard case .unsupported(let diagnostics) = try CoreExporter(registry: .greek123()).export(document, target: .candidate2025) else {
        Issue.record("Old context accepted schema3 notation"); return
    }
    #expect(diagnostics.first?.code == .resourceMismatch)
}

@Test func symbolContextRetainsAllFrozenGreekAliasAtomsAndBudgetsNewCoreSpaces() throws {
    let registry = try RegistrySnapshot.symbolsMain(), historical = try RegistrySnapshot.greek123()
    for entry in GreekCoverage.all {
        let newRequest = try GreekCoverage.request(entry.input, registry: registry)
        let actual = try GreekCoverage.compile(newRequest, registry: registry)
        let old = try GreekCoverage.compile(GreekCoverage.request(entry.input, registry: historical), registry: historical)
        #expect(actual.draft.nodes == old.draft.nodes && actual.draft.root == old.draft.root)
        #expect(actual.schemaVersion == 3 && old.schemaVersion == 2)
        let xml = try XMLDocument(xmlString: GreekCoverage.core(actual, registry: registry).markup)
        let mi = try #require(xml.nodes(forXPath: "//*[local-name()='mi']").first as? XMLElement)
        #expect(mi.stringValue?.utf8.elementsEqual(entry.text.utf8) == true)
        #expect(mi.sm02Attribute(forName: "mathvariant")?.stringValue == (entry.variant == .normal ? "normal" : nil))
    }
    let request = try GreekCoverage.request("x-y", registry: registry, budgets: .init(drawOperations: 8))
    let document = try GreekCoverage.compile(request, registry: registry)
    guard case .failed(let errors) = try CoreExporter(registry: registry).export(document, target: .candidate2025) else {
        Issue.record("New spacing elements escaped the Core element budget"); return
    }
    #expect(errors.first?.code == .resourceExhausted)
}

@Test func all540And675SourceAndIndependentCoreAtomsMatchAuthoritativeFacts() throws {
    let data = try Data(contentsOf: RegistryCoverage.repository.appendingPathComponent("Specs/A07/ledger.json"))
    let ledger = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let records = try #require(ledger["records"] as? [[String: Any]])
    let facts = Dictionary(uniqueKeysWithValues: try records.map { record in
        (try #require(record["input"] as? String), record)
    })
    for (registry, count) in [(try RegistrySnapshot.symbolsAMS(), 540), (try RegistrySnapshot.symbolsAll(), 675)] {
        let declarations = registry.manifest.symbols.filter { $0.id.hasPrefix("a07-") }
        #expect(declarations.count == count)
        for declaration in declarations {
            let fact = try #require(facts[declaration.input])
            let expected = try #require(fact["expectedCore"] as? [String: Any])
            let declarationBytes = try JSONSerialization.data(withJSONObject: #require(fact["declaration"]))
            let independent = try JSONDecoder().decode(SymbolDeclaration.self, from: declarationBytes)
            #expect(independent == declaration)
            for mode in [MathMode.inline, .display] {
                let request = try GreekCoverage.request(declaration.input, registry: registry, mode: mode)
                let actual = try GreekCoverage.compile(request, registry: registry)
                let kind = NotationKind.atom(text: independent.text, role: independent.role,
                    atomClass: independent.atomClass, variant: independent.variant)
                let origin = try NotationOrigin(spans: [request.sources.primary.span(0..<declaration.input.utf8.count)],
                    recipeID: "symbol:" + independent.id)
                #expect(actual.schemaVersion == 3 && actual.draft.producer == .compatibilityCompiler(revision: TeXCompiler.symbolsRevision))
                #expect(actual.draft.nodes.count == 1 && actual.draft.nodes[0].kind == kind)
                #expect(actual.draft.nodes[0].origin == origin)
                #expect(actual.draft.nodes[0].coreText == independent.coreText)
                #expect(actual.draft.nodes[0].compatibilityFace == independent.compatibilityFace)
                let id = NodeID(rawValue: 3007)
                let manual = try ValidatedNotationDocument(.init(sources: request.sources, registry: request.registry,
                    mode: mode, producer: .manualContractFixture(id: "B07.A07.independent"), root: id,
                    nodes: [.init(id: id, kind: kind, origin: origin,
                        compatibilityFace: independent.compatibilityFace, coreText: independent.coreText)],
                    atomContractRevision: SymbolAtomContract.revision))
                for doc in [actual, manual] {
                    let bundle = try GreekCoverage.core(doc, registry: registry)
                    let xml = try XMLDocument(xmlString: bundle.markup)
                    let token = try #require(xml.nodes(forXPath: "//*[local-name()='mi' or local-name()='mo' or local-name()='mn']").first as? XMLElement)
                    #expect(token.localName == expected["tag"] as? String)
                    #expect(token.stringValue?.utf8.elementsEqual((expected["text"] as! String).utf8) == true)
                    #expect(bundle.stylesheetRevision == CoreExporter.symbolsRevision && bundle.notation == doc)
                    #expect(bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
                    if token.localName == "mo" {
                        #expect(token.sm02Attribute(forName: "lspace")?.stringValue == "0em")
                        #expect(token.sm02Attribute(forName: "rspace")?.stringValue == "0em")
                        #expect(token.sm02Attribute(forName: "stretchy")?.stringValue == "false")
                        #expect(token.sm02Attribute(forName: "largeop")?.stringValue == "false")
                    }
                    if token.localName == "mi" && independent.variant == .normal {
                        #expect(token.sm02Attribute(forName: "mathvariant")?.stringValue == "normal")
                    }
                }
            }
        }
    }
}

@Test func ordinarySymbolMeaningDoesNotChangeItsSourceSpacingOrInferAliases() throws {
    let registry = try RegistrySnapshot.symbolsAll()
    let cases = [("\\prime", "′", "mo"), ("ℂ", "ℂ", "mi"), ("ℎ", "ℎ", "mi"),
        ("\\@nshortmid", "∤", "mo"), ("\\ldots", "…", "mo")]
    for (source, text, tag) in cases {
        let actual = try GreekCoverage.compile(GreekCoverage.request(source, registry: registry), registry: registry)
        let xml = try XMLDocument(xmlString: GreekCoverage.core(actual, registry: registry).markup)
        let element = try #require(xml.nodes(forXPath: "//*[local-name()='" + tag + "']").first)
        #expect(element.stringValue?.utf8.elementsEqual(text.utf8) == true)
    }
    let compiled = try GreekCoverage.compile(GreekCoverage.request("x\\prime y\\ldots z", registry: registry), registry: registry)
    let xml = try XMLDocument(xmlString: GreekCoverage.core(compiled, registry: registry).markup)
    let spaces = try xml.nodes(forXPath: "//*[local-name()='mspace']")
    #expect(spaces.count == 2) // Ordinary prime: no glue; inner ellipsis: thin glue both sides.
    for source in ["\\not=", "\\nshortmid", "\\gvertneqq", "\\mathbf{x}", "x'", "\\@not", "𝐀"] {
        try GreekCoverage.rejected(source, registry: registry, code: .unsupportedFeature)
    }
}
