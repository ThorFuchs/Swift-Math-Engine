import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

enum FontStyleCoverage {
    /// Test-only injection of the released finite type seam over actual frozen
    /// E08 symbols. This is a concrete development identity, not E selection.
    static func typeCandidate() throws -> RegistrySnapshot {
        let bytes = try RegistrySnapshot.symbolsAllManifestData()
        var object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        object["schemaVersion"] = 4
        object["atomContractRevision"] = FontStyleContract.revision
        object["revision"] = "B08.development.type-scope.v1"
        let fontStyle = FontStyleRegistry(commands: FontStyleRegistry.fontCommands,
            styles: FontStyleRegistry.styleCommands, recipeIDs: [], builtinNames: [])
        object["fontStyle"] = try JSONSerialization.jsonObject(with: InspectionEncoding.encode(fontStyle))
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
        return try .init(identity: .init(revision: object["revision"] as! String,
            digest: .init(SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())),
            manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    static func request(_ text: String, _ registry: RegistrySnapshot, mode: MathMode = .display,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B08.control", revision: 1), text: text, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, _ registry: RegistrySnapshot) throws -> ValidatedNotationDocument {
        guard case .compiled(let value) = try TeXCompiler(registry: registry).compile(request(text, registry)) else {
            throw ContractError.invalid("B08 control rejected: " + text)
        }
        return value
    }
    static func xml(_ notation: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> XMLDocument {
        guard case .exported(let bundle) = try CoreExporter(registry: registry).export(notation, target: .candidate2025) else {
            throw ContractError.invalid("B08 direct Core unavailable")
        }
        #expect(bundle.stylesheetRevision == CoreExporter.fontStyleRevision)
        #expect(bundle.resourceDependencies.isEmpty && bundle.css.isEmpty)
        return try XMLDocument(xmlString: bundle.markup)
    }
    static func values(_ xml: XMLDocument, _ xpath: String, attribute: String? = nil) throws -> [String] {
        try xml.nodes(forXPath: xpath).compactMap { node in
            attribute.map { (node as? XMLElement)?.sm02Attribute(forName: $0)?.stringValue } ?? node.stringValue
        }
    }
}

@Test func schema4RemainderStylesKeepGroupBoundariesAndTightSpacing() throws {
    let registry = try FontStyleCoverage.typeCandidate()
    let cases: [(String, [String], [String])] = [
        ("a\\scriptstyle+b", ["1"], []),
        ("{\\scriptstyle a+b}+c", ["1"], ["4", "4"]),
        ("\\scriptstyle a\\textstyle+b", ["1", "0"], ["4", "4"]),
        ("\\frac{\\displaystyle a+b}{c}", ["0"], ["4", "4"]),
        ("x^{\\displaystyle\\sum_{i=1}^n}y", ["0"], []),
        ("\\frac\\scriptscriptstyle ab", ["2"], []),
        ("\\textstyle", ["0"], [])
    ]
    for (source, levels, gaps) in cases {
        let document = try FontStyleCoverage.compile(source, registry)
        #expect(document.schemaVersion == 4 && document.draft.atomContractRevision == FontStyleContract.revision)
        #expect(document.draft.sources.primary.text == source)
        let xml = try FontStyleCoverage.xml(document, registry)
        #expect(try FontStyleCoverage.values(xml, "//*[local-name()='mstyle']", attribute: "scriptlevel") == levels, "\(source)")
        #expect(try FontStyleCoverage.values(xml, "//*[local-name()='mspace']", attribute: "data-tex-mu") == gaps, "\(source)")
        #expect(try FontStyleCoverage.values(xml, "//*[local-name()='annotation']") == [source])
        if source.contains("\\sum") { #expect(try xml.nodes(forXPath: "//*[local-name()='munderover']").count == 1) }
    }
    for style in FontStyleRegistry.styleCommands {
        let request = try FontStyleCoverage.request("a{" + style.spelling + " b}c", registry)
        let document = try #require(try TeXCompiler(registry: registry).compile(request).document)
        let scope = try #require(document.draft.nodes.first { $0.mathStyle == style.style })
        let span = try #require(scope.origin.spans.first)
        #expect(try request.sources.primary.slice(span) == style.spelling + " b")
    }
}

@Test func schema4EmptyFontsAndPrimitiveEligibilityFollowPinnedScanner() throws {
    let registry = try FontStyleCoverage.typeCandidate()
    let compiler = TeXCompiler(registry: registry)
    for command in FontStyleRegistry.fontCommands {
        let document = try FontStyleCoverage.compile(command.spelling + "{}a", registry)
        let scope = try #require(document.draft.nodes.first { $0.fontScope == command.alphabet })
        #expect(scope.atomClassOverride == (command.alphabet == .boldSymbol ? .ordinary : nil))
        #expect(document.draft.nodes.compactMap(\.fontRecipe).isEmpty) // No glyph recipe proof.
        _ = try FontStyleCoverage.xml(document, registry)
        for prefix in ["x^", "\\sqrt"] {
            let result = try compiler.compile(FontStyleCoverage.request(prefix + command.spelling + "{}", registry))
            if command.allowedInPrimitiveArgument { #expect(result.document != nil) }
            else { #expect(result.errors.map(\.code) == [.invalidSyntax]) }
        }
        #expect(try compiler.compile(FontStyleCoverage.request(command.spelling, registry)).errors.map(\.code) == [.invalidSyntax])
        #expect(try compiler.compile(FontStyleCoverage.request("\\frac" + command.spelling + "{}a", registry)).errors.map(\.code) == [.invalidSyntax])
    }
    for style in FontStyleRegistry.styleCommands {
        for prefix in ["x^", "\\sqrt"] {
            #expect(try compiler.compile(FontStyleCoverage.request(prefix + style.spelling + " a", registry)).errors.map(\.code) == [.invalidSyntax])
        }
    }
    // Fresh per-call state even after both syntax and budget failures.
    _ = try compiler.compile(FontStyleCoverage.request("\\mathbf{", registry))
    _ = try compiler.compile(FontStyleCoverage.request("\\scriptstyle a", registry, budgets: .init(nodes: 1)))
    #expect(try compiler.compile(FontStyleCoverage.request("a+b", registry)).document != nil)
}

@Test func schema4IndependentStyleNotationUsesActualRootAndAbsoluteStyle() throws {
    let registry = try FontStyleCoverage.typeCandidate()
    for mode in [MathMode.inline, .display] {
        let request = try FontStyleCoverage.request("a+b", registry, mode: mode)
        let ids: [NodeID] = [701, 900, 44, 512, 69].map { .init(rawValue: $0) }
        func origin(_ range: Range<Int>) throws -> NotationOrigin { try .init(spans: [request.sources.primary.span(range)]) }
        // Constructed directly in shuffled storage order, without compiler output.
        // The source archive labels this independent notation; no source claim.
        let nodes: [NotationNode] = try [
            .init(id: ids[3], kind: .atom(text: "+", role: .symbol, atomClass: .binary, variant: .normal), origin: origin(1..<2)),
            .init(id: ids[1], kind: .row([ids[2], ids[3], ids[4]]), origin: origin(0..<3)),
            .init(id: ids[4], kind: .atom(text: "b", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin(2..<3)),
            .init(id: ids[0], kind: .group(ids[1]), origin: origin(0..<3), mathStyle: .script),
            .init(id: ids[2], kind: .atom(text: "a", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin(0..<1))
        ]
        let manual = try ValidatedNotationDocument(.init(sources: request.sources, registry: registry.identity, mode: mode,
            producer: .manualContractFixture(id: "B08.independent.scriptstyle"), root: ids[0], nodes: nodes,
            atomContractRevision: FontStyleContract.revision))
        let xml = try FontStyleCoverage.xml(manual, registry)
        #expect(try FontStyleCoverage.values(xml, "//*[local-name()='mi' or local-name()='mo']") == ["a", "+", "b"])
        #expect(try FontStyleCoverage.values(xml, "//*[local-name()='mstyle']", attribute: "scriptlevel") == ["1"])
        #expect(try FontStyleCoverage.values(xml, "//*[local-name()='mstyle']", attribute: "displaystyle") == ["false"])
        #expect(try xml.nodes(forXPath: "//*[local-name()='mspace']").isEmpty)
        #expect(try FontStyleCoverage.values(xml, "//*[local-name()='mo']", attribute: "data-effective-atom-class") == ["binary"])
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(manual)) == manual)
    }
}

@Test func selectedF1CompilesAllEightUnchangedFontStyleFixturesToLogicalCore() throws {
    let registry = try RegistrySnapshot.fontsF1()
    let expected = [
        ["ℝ", "+", "ℂ"], ["ℱ", "(", "x", ")"], ["𝔤"],
        ["𝖠", "𝖡", "𝖢", "𝗑", "𝗒", "𝗓"], ["𝙰", "𝙱", "𝙲", "𝟷", "𝟸", "𝟹"],
        ["𝜶", "+", "𝒙"], ["𝑎", "𝑏", "𝑐", "+", "a", "b", "c"], ["a", "b", "+", "a", "b"]
    ]
    let compiler = TeXCompiler(registry: registry)
    for index in expected.indices {
        let fixtureID = String(format: "g12-f%02d", index + 1)
        let request = try RegistryCoverage.request(fixtureID, registry: registry)
        let notation = try #require(try compiler.compile(request).document, "\(fixtureID)")
        let xml = try FontStyleCoverage.xml(notation, registry)
        #expect(try FontStyleCoverage.values(xml, "//*[local-name()='mi' or local-name()='mo' or local-name()='mn']") == expected[index], "\(fixtureID)")
        #expect(try FontStyleCoverage.values(xml, "//*[@mathvariant]", attribute: "mathvariant").allSatisfy { $0 == "normal" })
        for node in notation.draft.nodes { try request.sources.validate(node.origin) }
    }
}

@Test func selectedF2All561WideAndTwelveCompanionsKeepIndependentUnicodeMeaning() throws {
    let registry = try RegistrySnapshot.fontsF2()
    let bytes = try Data(contentsOf: RegistryCoverage.repository.appendingPathComponent("Coordination/W01/Outbox/B/B08/Inputs/literal-facts.json"))
    let facts = try #require(JSONSerialization.jsonObject(with: bytes) as? [[String: Any]])
    #expect(facts.count == 573)
    let compiler = TeXCompiler(registry: registry), exporter = CoreExporter(registry: registry)
    for fact in facts {
        let source = fact["source"] as! String, core = fact["core"] as! [String: Any]
        for mode in [MathMode.inline, .display] {
            let request = try FontStyleCoverage.request(source, registry, mode: mode)
            let document = try #require(try compiler.compile(request).document, "\(source)")
            #expect(document.draft.sources == request.sources && document.draft.mode == mode)
            #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(document)) == document)
            guard case .exported(let bundle) = try exporter.export(document, target: .candidate2025) else {
                throw ContractError.invalid("Literal Core rejected " + source)
            }
            let xml = try XMLDocument(xmlString: bundle.markup)
            let tokens = try xml.nodes(forXPath: "//*[local-name()='mi' or local-name()='mn' or local-name()='mo']")
            #expect(tokens.count == 1)
            #expect(tokens.first?.localName == core["tag"] as? String)
            #expect(tokens.first?.stringValue?.utf8.elementsEqual((core["text"] as! String).utf8) == true)
            let atom = try #require(document.draft.nodes.first { $0.fontRecipe != nil })
            #expect(atom.fontRecipe?.physicalFace.rawValue == fact["physicalFace"] as? String)
            #expect(atom.fontRecipe?.metricFace.rawValue == fact["metricFace"] as? String)
            if fact["kind"] as? String == "wide" {
                #expect(atom.fontRecipe?.source.text.utf8.elementsEqual(source.utf8) == true)
                #expect(atom.origin.spans == [try request.sources.primary.span(0..<source.utf8.count)])
                #expect(atom.fontRecipe?.sourceKind == .wideLiteral)
            }
        }
    }
}

@Test func selectedFontScopesReplaceRestoreAndKeepIntrinsicLiteralAndAliasOrigins() throws {
    let registry = try RegistrySnapshot.fontsF2()
    let compiler = TeXCompiler(registry: registry)
    let cases: [(String, [String])] = [
        ("\\mathbf{a\\mathit{b}c}d", ["𝐚", "𝑏", "𝐜", "d"]),
        ("\\mathit{𝐀a}a", ["𝐀", "𝑎", "a"]),
        ("\\mathbf{\\varGamma}\\varGamma", ["𝛤", "𝛤"]),
        ("\\mathbf{ℬ}\\Bbbk", ["ℬ", "𝕜"])
    ]
    for (source, expected) in cases {
        let notation = try FontStyleCoverage.compile(source, registry)
        let xml = try FontStyleCoverage.xml(notation, registry)
        #expect(try FontStyleCoverage.values(xml, "//*[local-name()='mi' or local-name()='mn' or local-name()='mo']") == expected)
    }
    let coordinateRequest = try FontStyleCoverage.request("a𝐀b", registry)
    let coordinateDocument = try #require(try compiler.compile(coordinateRequest).document)
    let wide = try #require(coordinateDocument.draft.nodes.first { $0.fontRecipe?.sourceKind == .wideLiteral })
    let wideSpan = try #require(wide.origin.spans.first)
    #expect(wideSpan.start == 1 && wideSpan.end == 5)
    #expect(try coordinateRequest.sources.primary.utf16Range(wideSpan) == 1..<3)
    let aliasRequest = try FontStyleCoverage.request("ℬ\\Bbbk ", registry)
    let aliases = try #require(try compiler.compile(aliasRequest).document)
    let expansions = aliases.draft.nodes.flatMap(\.origin.expansions)
    #expect(expansions.map(\.macroName) == ["ℬ", "\\Bbbk"])
    #expect(expansions.map { $0.invocation.start } == [0, 3])
    #expect(expansions.map { $0.invocation.end } == [3, 8])
    #expect(expansions.allSatisfy { $0.fontDefinition != nil && $0.pinnedDefinition == nil })
    for expansion in expansions { try aliasRequest.sources.validate(.init(spans: [expansion.invocation], expansions: [expansion])) }
    let definition = try FontBuiltinDefinition(macroName: "ℬ")
    let text = "ℬℬ"
    let budget = text.utf8.count + definition.replacement.text.utf8.count
    #expect(try compiler.compile(FontStyleCoverage.request(text, registry, budgets: .init(sourceBytes: budget, expansionSteps: 2))).document != nil)
    #expect(try compiler.compile(FontStyleCoverage.request(text, registry, budgets: .init(sourceBytes: budget, expansionSteps: 1))).errors.map(\.code) == [.resourceExhausted])
    #expect(try compiler.compile(FontStyleCoverage.request(text, registry, budgets: .init(sourceBytes: budget - 1))).errors.map(\.code) == [.resourceExhausted])
    #expect(try compiler.compile(FontStyleCoverage.request("a+b", registry)).document != nil)
}

@Test func selectedFontNormalizationAndBoldSymbolClassesSurviveScriptsAndOuterLists() throws {
    let registry = try RegistrySnapshot.fontsF1()
    let cases: [(String, [String], [String], [String])] = [
        ("a\\mathbf{+}b", ["4", "4"], [], ["binary"]),
        ("a\\mathbf{{+}}b", [], [], ["ordinary"]),
        ("a\\mathbf{+b}c", [], [], ["ordinary"]),
        ("a\\boldsymbol{+}b", ["4", "4"], ["binary"], ["ordinary"]),
        ("a\\boldsymbol{\\mathbf{+}}b", [], ["ordinary"], ["ordinary"]),
        ("\\boldsymbol{+}", [], ["ordinary"], ["ordinary"]),
        ("a\\mathbf{+}^2b", ["4", "4"], [], ["binary"])
    ]
    for (source, gaps, overrides, tokenClasses) in cases {
        let notation = try FontStyleCoverage.compile(source, registry)
        let xml = try FontStyleCoverage.xml(notation, registry)
        #expect(try FontStyleCoverage.values(xml, "//*[local-name()='mspace']", attribute: "data-tex-mu") == gaps, "\(source)")
        #expect(try FontStyleCoverage.values(xml, "//*[@data-atom-class-override]", attribute: "data-effective-atom-class") == overrides, "\(source)")
        #expect(try FontStyleCoverage.values(xml, "//*[local-name()='mo']", attribute: "data-effective-atom-class") == tokenClasses, "\(source)")
    }
}

private extension CompileOutcome {
    var document: ValidatedNotationDocument? { if case .compiled(let value) = self { value } else { nil } }
    var errors: [Diagnostic] { if case .rejected(let values) = self { values } else { [] } }
}
