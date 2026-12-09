// B-owned parser/direct-Core regression sources. M's four delegated target
// contract files/checker remain independent. Execution is recorded separately.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum PrimaryAuthoring {
    static func request(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        _ budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B13.primary", revision: 1), text: source, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ source: String, _ registry: RegistrySnapshot, _ mode: MathMode = .inline,
                        _ budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        guard case .completed(.compiled(let document)) = try MathEngine(compiler: TeXCompiler(registry: registry))
            .compile(request(source, registry, mode, budgets)) else { throw ContractError.invalid("Authoring source rejected: " + source) }
        #expect(document.schemaVersion == 7 && document.draft.atomContractRevision == AuthoringContract.revision)
        #expect(document.draft.producer == .compatibilityCompiler(revision: "W14.B.TeX.authoring.v1"))
        #expect(document.draft.sources.definitions.isEmpty)
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(document)) == document)
        for node in document.draft.nodes { try document.draft.sources.validate(node.origin) }
        return document
    }
    static func tables(_ doc: ValidatedNotationDocument) -> [(NotationNode, [[NodeID]], TableIntent)] {
        doc.draft.nodes.compactMap { node in
            if case .table(let rows, let intent) = node.kind { return (node, rows, intent) }
            return nil
        }
    }
    static func export(_ document: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> (CoreExportBundle, XMLDocument) {
        guard case .exported(let bundle) = try MathEngine(exporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle)).export(document) else {
            throw ContractError.invalid("Authoring Core did not export")
        }
        #expect(bundle.stylesheetRevision == "W14.B.Core.authoring.v1" && bundle.notation == document)
        #expect(bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
        return (bundle, try XMLDocument(xmlString: bundle.markup))
    }
    static func unsupportedCore(_ document: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws {
        guard case .unsupported(let errors) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(document, target: .candidate2025) else {
            Issue.record("Authored option was silently dropped by Core"); return
        }
        #expect(errors.map(\.code) == [.unsupportedFeature] && errors.allSatisfy { $0.backend == .core && !$0.spans.isEmpty })
    }
    static func source(_ name: String, _ body: String, _ argument: String? = nil) -> String {
        let config = argument ?? (["array", "darray"].contains(name) ? "{c}" : name == "subarray" ? "{c}" : name == "alignedat" ? "{1}" : "")
        return #"\begin{"# + name + "}" + config + body + #"\end{"# + name + "}"
    }
    static func authoredText(_ origin: NotationOrigin, _ document: ValidatedNotationDocument) throws -> String {
        let span = try #require(origin.spans.first)
        #expect(origin.spans.count == 1 && span.source == document.draft.sources.primary.key)
        return String(decoding: Array(document.draft.sources.primary.text.utf8)[span.start..<span.end], as: UTF8.self)
    }
    static func manual(_ authoring: TableAuthoringIntent, registry: RegistrySnapshot, budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let input = try request("a", registry, .inline, budgets), origin = try NotationOrigin(spans: [input.sources.primary.span(0..<1)])
        let cell = NodeID(rawValue: 0), table = NodeID(rawValue: 1)
        return try .init(.init(sources: input.sources, registry: registry.identity, mode: .inline, producer: .manualContractFixture(id: "B13.manual-control"),
            root: table, nodes: [.init(id: cell, kind: .row([]), origin: origin),
                .init(id: table, kind: .table(rows: [[cell]], intent: .init(environment: .array, columnAlignments: [.center], authoring: authoring)), origin: origin)],
            atomContractRevision: registry.manifest.atomContractRevision), budgets: budgets)
    }
}

@Test func authoringAllPositiveSpellingsRetainIndependentUnitsStyleWidthsAndOrigins() throws {
    let registry = try RegistrySnapshot.authoringPrimary()
    let inputs: [(String, ExplicitSpaceIntent, Double)] = [
        (#"\,"#, .thinMu, 3), (#"\thinspace"#, .thinMu, 3), (#"\:"#, .mediumMu, 4), (#"\>"#, .mediumMu, 4),
        (#"\medspace"#, .mediumMu, 4), (#"\;"#, .thickMu, 5), (#"\thickspace"#, .thickMu, 5),
        (#"\enspace"#, .halfEm, 0.5), (#"\enskip"#, .halfEm, 0.5), (#"\quad"#, .em, 1), (#"\qquad"#, .doubleEm, 2)]
    for (prefix, q, tight) in [("", 1.0, false), (#"\scriptstyle "#, 1.171, true), (#"\scriptscriptstyle "#, 1.472, true)] {
        for (spelling, intent, amount) in inputs {
            for mode in [MathMode.inline, .display] {
                let document = try PrimaryAuthoring.compile(prefix + "α" + spelling + " b", registry, mode)
                let space = try #require(document.draft.nodes.first { $0.spaceIntent != nil })
                #expect(space.kind == .row([]) && space.spaceIntent == intent && space.glueIntent == nil && space.atomClassOverride == nil)
                #expect(try PrimaryAuthoring.authoredText(space.origin, document) == spelling)
                #expect(space.origin.recipeID == AuthoringContract.spaceRecipeID && space.origin.expansions.isEmpty)
                let (bundle, xml) = try PrimaryAuthoring.export(document, registry)
                #expect(bundle.diagnostics.contains { $0.featureID == "core-authoring-spaces" && $0.code == .fidelityLoss })
                let owners = try xml.nodes(forXPath: "//*[@data-node='\(space.id.rawValue)']")
                #expect(owners.count == 1)
                let owner = try #require(owners.first as? XMLElement)
                let element: XMLElement
                if tight && intent.unit == .em {
                    #expect(owner.name == "mstyle" && owner.childCount == 1)
                    #expect(owner.sm02Attribute(forName: "scriptlevel")?.stringValue == "0" && owner.sm02Attribute(forName: "displaystyle")?.stringValue == "false")
                    element = try #require(owner.children?.first as? XMLElement)
                    #expect(element.name == "mspace" && element.attributes?.count == 1)
                    #expect(element.sm02Attribute(forName: "data-node") == nil && element.sm02Attribute(forName: "data-origin") == nil)
                } else { element = owner; #expect(element.name == "mspace") }
                if intent.unit == .em { #expect(element.sm02Attribute(forName: "data-tex-mu") == nil) }
                let encodedOrigin = try #require(owner.sm02Attribute(forName: "data-origin")?.stringValue)
                #expect(try JSONDecoder().decode(NotationOrigin.self, from: Data(encodedOrigin.utf8)) == space.origin)
                let width = try #require(element.sm02Attribute(forName: "width")?.stringValue)
                let value = try #require(Double(width.replacingOccurrences(of: "em", with: "")))
                #expect(abs(value - (intent.unit == .mu ? amount / 18 * q : amount)) < 1e-11)
            }
        }
    }
}

@Test func authoringExplicitSpacesAreNeutralToBinaryCancellationAndDoNotCreateBarriers() throws {
    let registry = try RegistrySnapshot.authoringPrimary()
    for (source, expected) in [(#"a+\,b"#, "binary"), (#"a\quad+b"#, "binary"), (#"a\,+\,b"#, "binary"),
                               (#"+\,b"#, "ordinary"), (#"a+\,"#, "ordinary")] {
        let doc = try PrimaryAuthoring.compile(source, registry), (_, xml) = try PrimaryAuthoring.export(doc, registry)
        let plus = try #require(try xml.nodes(forXPath: "//*[local-name()='mo'][text()='+']").first as? XMLElement)
        #expect(plus.sm02Attribute(forName: "data-effective-atom-class")?.stringValue == expected)
        #expect(doc.draft.nodes.filter { $0.spaceIntent != nil }.allSatisfy { $0.kind == .row([]) && $0.atomClassOverride == nil })
    }
}

@Test func authoringSubstackUsesRealUniqueScriptTablesAndOnlyRootRecipe() throws {
    let registry = try RegistrySnapshot.authoringPrimary()
    let cases: [(String, Int)] = [("", 0), ("a", 1), (#"a\\b"#, 2), (#"a\\b\\c"#, 3), (#"{}\\a"#, 2), (#"a\\"#, 1), (#"a\\\\b"#, 3)]
    for (body, count) in cases {
        for mode in [MathMode.inline, .display] {
            let source = #"\substack{"# + body + "}", doc = try PrimaryAuthoring.compile(source, registry, mode)
            let (root, rows, intent) = try #require(PrimaryAuthoring.tables(doc).first)
            #expect(root.origin.recipeID == AuthoringContract.substackRecipeID && root.id == doc.draft.root)
            #expect(try PrimaryAuthoring.authoredText(root.origin, doc) == source)
            #expect(intent.environment == .subarray && intent.cellStyle == .script && intent.authoring == nil)
            #expect(intent.columnAlignments == (count == 0 ? [] : [.center]) && rows.count == count)
            #expect(Set(rows.flatMap { $0 }).count == count)
            #expect(doc.draft.nodes.filter { $0.origin.recipeID == AuthoringContract.substackRecipeID }.count == 1)
            let (_, xml) = try PrimaryAuthoring.export(doc, registry)
            #expect(try xml.nodes(forXPath: "//*[local-name()='mtr']").count == count)
            for cell in try xml.nodes(forXPath: "//*[local-name()='mtd']") {
                let wrapper = try #require(cell.children?.first as? XMLElement)
                #expect(wrapper.sm02Attribute(forName: "scriptlevel")?.stringValue == "1")
                #expect(wrapper.sm02Attribute(forName: "displaystyle")?.stringValue == "false")
            }
        }
    }
    for source in [#"\substack{\substack{a\\b}\\c}"#, #"\sum_{\substack{i=1\\j=1}}a_{ij}"#,
                   #"x^{\substack{a\\b}}"#, PrimaryAuthoring.source("matrix", #"\substack{a\\b}&c\\d&e"#)] {
        let doc = try PrimaryAuthoring.compile(source, registry)
        let actual = doc.draft.nodes.filter { $0.origin.recipeID == AuthoringContract.substackRecipeID }
        #expect(!actual.isEmpty)
        for node in actual { if case .table(_, let intent) = node.kind { #expect(intent.environment == .subarray) } else { Issue.record("Substack work marked on a child") } }
        _ = try PrimaryAuthoring.export(doc, registry)
    }
}

@Test func authoringAllTwentyThreeEnvironmentsRetainDistancesAndOrderedSolidBoundaries() throws {
    let registry = try RegistrySnapshot.authoringPrimary()
    let names = TableEnvironment.legacyCases.map(\.rawValue)
    #expect(names.count == 23)
    for name in names {
        for mode in [MathMode.inline, .display] {
            let source = PrimaryAuthoring.source(name, #"\hline a\\[2pt]\hline b\\[.25em]\hline"#)
            let doc = try PrimaryAuthoring.compile(source, registry, mode)
            let (_, rows, intent) = try #require(PrimaryAuthoring.tables(doc).first), metadata = try #require(intent.authoring)
            #expect(rows.count == 2 && rows.allSatisfy { $0.count == 1 })
            #expect(metadata.rowDistances.map(\.row) == [0, 1])
            #expect(metadata.rowDistances.map(\.length) == [.init(value: 2, unit: .pt), .init(value: 0.25, unit: .em)])
            #expect(metadata.horizontalRules.map(\.boundary) == [0, 1, 2])
            #expect(metadata.horizontalRules.allSatisfy { $0.style == .solid } && metadata.verticalRules.isEmpty)
            #expect(try metadata.rowDistances.map { try PrimaryAuthoring.authoredText($0.origin, doc) } == [#"\\[2pt]"#, #"\\[.25em]"#])
            #expect(try metadata.horizontalRules.map { try PrimaryAuthoring.authoredText($0.origin, doc) } == Array(repeating: #"\hline"#, count: 3))
            try PrimaryAuthoring.unsupportedCore(doc, registry)
            if case .unsupported(let errors) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025) {
                #expect(errors.flatMap(\.spans) == (metadata.rowDistances.map(\.origin) + metadata.horizontalRules.map(\.origin)).flatMap(\.spans))
            }
        }
    }
}

@Test func authoringLiteralDistancesKeepTerminalRowAndDoNotNormalizeInternalWhitespace() throws {
    let registry = try RegistrySnapshot.authoringPrimary()
    for (literal, value, unit) in [("0pt", 0.0, TableLengthUnit.pt), (" + 2 pt ", 2, .pt), (".25em", 0.25, .em),
                                    ("000.500ex", 0.5, .ex), ("2.pt", 2, .pt), ("1024em", 1024, .em), (".000001pt", 0.000001, .pt)] {
        let doc = try PrimaryAuthoring.compile(PrimaryAuthoring.source("matrix", #"a\\["# + literal + "]"), registry)
        let (_, rows, intent) = try #require(PrimaryAuthoring.tables(doc).first), distance = try #require(intent.authoring?.rowDistances.first)
        #expect(rows.count == 1 && distance.row == 0 && distance.length == .init(value: value, unit: unit))
        #expect(try PrimaryAuthoring.authoredText(distance.origin, doc) == #"\\["# + literal + "]")
        try PrimaryAuthoring.unsupportedCore(doc, registry)
    }
    let empty = try PrimaryAuthoring.compile(PrimaryAuthoring.source("matrix", #"\\[2pt]"#), registry)
    #expect(PrimaryAuthoring.tables(empty).first?.1.count == 1)
}

@Test func authoringPreambleUsesEffectiveColumnsAndKeepsActualZeroBoundary() throws {
    let registry = try RegistrySnapshot.authoringPrimary()
    for (preamble, body, columns, boundaries) in [("|c|cc", "a", 1, [0, 1]), ("l|c|r", "a&b", 2, [1, 2]),
                                                ("|c", "", 0, [0]), ("|c|", "{}", 1, [0, 1])] {
        let doc = try PrimaryAuthoring.compile(PrimaryAuthoring.source("array", body, "{" + preamble + "}"), registry)
        let (_, rows, intent) = try #require(PrimaryAuthoring.tables(doc).first), metadata = try #require(intent.authoring)
        #expect(intent.columnAlignments.count == columns && metadata.verticalRules.map(\.boundary) == boundaries)
        #expect(rows.count == (columns == 0 ? 0 : 1))
        #expect(try metadata.verticalRules.map { try PrimaryAuthoring.authoredText($0.origin, doc) } == Array(repeating: "|", count: boundaries.count))
        try PrimaryAuthoring.unsupportedCore(doc, registry)
    }
    let zero = try PrimaryAuthoring.compile(PrimaryAuthoring.source("matrix", #"\hline"#), registry)
    let (_, rows, intent) = try #require(PrimaryAuthoring.tables(zero).first)
    #expect(rows.isEmpty && intent.columnAlignments.isEmpty && intent.authoring?.horizontalRules.map(\.boundary) == [0])
    try PrimaryAuthoring.unsupportedCore(zero, registry)
}

@Test func authoringMalformedReservedAndBudgetFailuresHaveFreshSourceState() throws {
    let registry = try RegistrySnapshot.authoringPrimary(), compiler = TeXCompiler(registry: registry)
    let baselineRequest = try PrimaryAuthoring.request(#"a\quad b"#, registry)
    guard case .compiled(let before) = try compiler.compile(baselineRequest) else { throw ContractError.invalid("Missing authoring baseline") }
    var controls: [(String, Diagnostic.Code, EngineBudgets)] = [
        (#"\substack"#, .invalidSyntax, .init()), (#"\substack a"#, .invalidSyntax, .init()), (#"\substack{a&b}"#, .invalidSyntax, .init()),
        (#"\substack{a"#, .invalidSyntax, .init()), (#"\substack{\substack{a}}"#, .resourceExhausted, .init(expansionSteps: 1)),
        (#"\substack{a}"#, .resourceExhausted, .init(nodes: 1)), (#"\substack{a}"#, .resourceExhausted, .init(depth: 1)),
        (#"\hline a"#, .invalidSyntax, .init()), (PrimaryAuthoring.source("matrix", #"a\hline"#), .invalidSyntax, .init()),
        (PrimaryAuthoring.source("matrix", #"a&\hline b"#), .invalidSyntax, .init()), (PrimaryAuthoring.source("matrix", #"{\hline a}"#), .invalidSyntax, .init()),
        (PrimaryAuthoring.source("matrix", #"\hline\hline a"#), .unsupportedFeature, .init()), (PrimaryAuthoring.source("matrix", #"\hdashline a"#), .unsupportedFeature, .init()),
        (PrimaryAuthoring.source("array", "a", "{||c}"), .unsupportedFeature, .init()), (PrimaryAuthoring.source("array", "a", "{c:}"), .unsupportedFeature, .init()),
        (PrimaryAuthoring.source("array", "a", "{cc|}"), .unsupportedFeature, .init()), (PrimaryAuthoring.source("array", "", "{c|}"), .unsupportedFeature, .init()),
        (PrimaryAuthoring.source("array", "a&b", "{c}"), .invalidSyntax, .init()),
        (PrimaryAuthoring.source("matrix", #"a\cr[2pt]b"#), .unsupportedFeature, .init()),
        // Spaced '[' stays ordinary source; this selected registry does not admit
        // that bare atom. This is no assertion about a reference rejection.
        (PrimaryAuthoring.source("matrix", #"a\\ [2pt]b"#), .unsupportedFeature, .init()),
        (PrimaryAuthoring.source("matrix", #"\hline a"#) + PrimaryAuthoring.source("matrix", #"\hline b"#), .resourceExhausted, .init(drawOperations: 1))]
    for command in [#"\!"#, #"\negthinspace"#, #"\negmedspace"#, #"\negthickspace"#, #"\kern"#, #"\hskip"#, #"\text{a}"#] {
        controls.append((command, .unsupportedFeature, .init()))
    }
    for (literal, code) in [("1 2pt", Diagnostic.Code.invalidSyntax), ("1. 2pt", .invalidSyntax), ("1e2pt", .invalidSyntax),
                            ("NaNpt", .invalidSyntax), ("Infinitypt", .invalidSyntax), ("2%\npt", .invalidSyntax), ("2\tpt", .invalidSyntax),
                            ("2\npt", .invalidSyntax), (#"\quad pt"#, .invalidSyntax), ("2zz", .invalidSyntax), (".pt", .invalidSyntax),
                            ("2pt x", .invalidSyntax), ("2pt}a{", .invalidSyntax), ("-2pt", .unsupportedFeature), ("-0pt", .unsupportedFeature),
                            ("2mu", .unsupportedFeature), ("2cm", .unsupportedFeature), ("1024.000001pt", .resourceExhausted),
                            ("0000000000000pt", .resourceExhausted), (".0000000pt", .resourceExhausted)] {
        controls.append((PrimaryAuthoring.source("matrix", #"a\\["# + literal + "]b"), code, .init()))
    }
    controls.append((PrimaryAuthoring.source("matrix", #"a\\[2pt"#), .invalidSyntax, .init()))
    for (source, code, budgets) in controls {
        guard case .rejected(let errors) = try compiler.compile(PrimaryAuthoring.request(source, registry, .inline, budgets)) else {
            Issue.record("Expected authoring source diagnostic: \(source)"); continue
        }
        #expect(errors.map(\.code) == [code] && errors.allSatisfy { $0.backend == .source && !$0.spans.isEmpty })
        guard case .compiled(let after) = try compiler.compile(baselineRequest) else { throw ContractError.invalid("Authoring failure leaked state") }
        #expect(try InspectionEncoding.encode(after) == InspectionEncoding.encode(before))
    }
    _ = try PrimaryAuthoring.compile(#"\substack{a}"#, registry, .inline, .init(expansionSteps: 1))
}

@Test func authoringManualMetadataUsesSharedValidationAndExplicitCoreUnsupported() throws {
    let registry = try RegistrySnapshot.authoringPrimary(), request = try PrimaryAuthoring.request("a", registry)
    let origin = try NotationOrigin(spans: [request.sources.primary.span(0..<1)])
    let distance = TableRowDistance(row: 0, length: .init(value: 2, unit: .pt), origin: origin)
    #expect(throws: ContractError.self) { try PrimaryAuthoring.manual(.init(rowDistances: [distance, distance]), registry: registry) }
    #expect(throws: ContractError.self) { try PrimaryAuthoring.manual(.init(rowDistances: [.init(row: 0, length: .init(value: .nan, unit: .em), origin: origin)]), registry: registry) }
    #expect(throws: ContractError.self) { try PrimaryAuthoring.manual(.init(rowDistances: [.init(row: 0, length: .init(value: 1025, unit: .em), origin: origin)]), registry: registry) }
    #expect(throws: ContractError.self) { try PrimaryAuthoring.manual(.init(horizontalRules: [.init(boundary: 1, style: .solid, origin: origin), .init(boundary: 0, style: .solid, origin: origin)]), registry: registry) }
    #expect(throws: ContractError.self) { try PrimaryAuthoring.manual(.init(verticalRules: [.init(boundary: 2, style: .solid, origin: origin)]), registry: registry) }
    #expect(throws: ContractError.self) { try PrimaryAuthoring.manual(.init(horizontalRules: [.init(boundary: 0, style: .solid, origin: .init(spans: []))]), registry: registry) }
    let dashed = try PrimaryAuthoring.manual(.init(horizontalRules: [.init(boundary: 0, style: .dashed, origin: origin)]), registry: registry)
    try PrimaryAuthoring.unsupportedCore(dashed, registry)
    let negative = NodeID(rawValue: 0)
    let typedNegative = try ValidatedNotationDocument(.init(sources: request.sources, registry: registry.identity, mode: .inline,
        producer: .manualContractFixture(id: "B13.negative-reserved"), root: negative,
        nodes: [.init(id: negative, kind: .row([]), origin: origin, spaceIntent: .negativeThinMu)], atomContractRevision: AuthoringContract.revision))
    try PrimaryAuthoring.unsupportedCore(typedNegative, registry)
}

@Test func authoringOldSelectionsAndExplicitCorePolicyRemainFrozen() throws {
    for registry in [try RegistrySnapshot.tablesPrimary(), try .tablesStretch(), try .operatorsAndDelimiters()] {
        for source in [#"a\quad b"#, #"\substack{a\\b}"#, PrimaryAuthoring.source("matrix", #"a\\[2pt]b"#), PrimaryAuthoring.source("matrix", #"\hline a"#)] {
            guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(PrimaryAuthoring.request(source, registry)) else {
                Issue.record("Old selection privately activated authoring"); continue
            }
            #expect(errors.map(\.code) == [.unsupportedFeature])
        }
        guard case .compiled(let legacy) = try TeXCompiler(registry: registry).compile(PrimaryAuthoring.request(#"a\,b"#, registry)) else { throw ContractError.invalid("Old thin control rejected") }
        #expect(legacy.draft.nodes.contains { $0.glueIntent == .thin } && legacy.draft.nodes.allSatisfy { $0.spaceIntent == nil })
    }
    let registry = try RegistrySnapshot.authoringPrimary(), doc = try PrimaryAuthoring.compile(#"a\,b"#, registry)
    guard case .unsupported(let errors) = try CoreExporter(registry: registry).export(doc, target: .candidate2025) else {
        Issue.record("New Core selection privately changed legacy policy default"); return
    }
    #expect(errors.map(\.code) == [.resourceMismatch])
}

@Test func authoringFixedEmWrapperKeepsNeighborStyleAndChargesGeneratedElement() throws {
    let registry = try RegistrySnapshot.authoringPrimary()
    let doc = try PrimaryAuthoring.compile(#"\scriptstyle a\quad b"#, registry)
    let (_, xml) = try PrimaryAuthoring.export(doc, registry)
    let spaces = doc.draft.nodes.filter { $0.spaceIntent != nil }
    let space = try #require(spaces.first)
    let wrapper = try #require(try xml.nodes(forXPath: "//*[@data-node='\(space.id.rawValue)']").first as? XMLElement)
    #expect(wrapper.name == "mstyle" && wrapper.children?.count == 1)
    let activeScope = try #require(try wrapper.nodes(forXPath: "ancestor::*[@scriptlevel][1]").first as? XMLElement)
    #expect(activeScope.sm02Attribute(forName: "scriptlevel")?.stringValue == "1")
    #expect(wrapper.previousSibling?.stringValue == "a" && wrapper.nextSibling?.stringValue == "b")
    #expect(try xml.nodes(forXPath: "//*[local-name()='mspace']").count == 1)
    let count = try xml.nodes(forXPath: "//*").count
    let justEnough = try PrimaryAuthoring.compile(#"\scriptstyle a\quad b"#, registry, .inline, .init(drawOperations: count))
    _ = try PrimaryAuthoring.export(justEnough, registry)
    let exhausted = try PrimaryAuthoring.compile(#"\scriptstyle a\quad b"#, registry, .inline, .init(drawOperations: count - 1))
    guard case .failed(let diagnostics) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(exhausted, target: .candidate2025) else {
        Issue.record("Fixed-em anonymous generated element was not charged"); return
    }
    #expect(diagnostics.map(\.code) == [.resourceExhausted])
}
