import Foundation
import Testing
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathContractFixtures

private func changed(_ document: ValidatedNotationDocument, root: NodeID? = nil,
                     nodes: [NotationNode]? = nil) -> NotationDraft {
    let draft = document.draft
    return .init(sources: draft.sources, registry: draft.registry, mode: draft.mode,
                 producer: draft.producer, root: root ?? draft.root, nodes: nodes ?? draft.nodes)
}

@Test func unicodeSpansUseUTF8ScalarsAndExactRevisions() throws {
    let source = SourceDocument(key: .init(documentID: "unicode", revision: 7), text: "a𝛼e\u{301}", profile: .katex019)
    let span = try source.span(1..<5)
    #expect(try source.slice(span) == "𝛼")
    #expect(try source.utf16Range(span) == 1..<3)
    #expect(try source.slice(source.span(6..<8)) == "\u{301}")
    #expect(throws: ContractError.self) { try source.span(2..<5) }
    #expect(throws: ContractError.self) {
        try source.validate(.init(source: .init(documentID: "unicode", revision: 6), start: 1, end: 5))
    }
    #expect(throws: ContractError.self) {
        try SourceDocument(key: source.key, utf8: Data([0xff]), profile: .katex019)
    }
}

@Test func canonicallyEquivalentSpellingsRemainDistinctSourceAndCacheRecords() throws {
    let key = SourceKey(documentID: "unicode-identity", revision: 1)
    let composed = SourceDocument(key: key, text: "é", profile: .katex019)
    let decomposed = SourceDocument(key: key, text: "e\u{301}", profile: .katex019)
    #expect(composed.text == decomposed.text) // Swift's ordinary String equality.
    #expect(composed != decomposed)
    #expect(Set([composed, decomposed]).count == 2)
    let bytes = try InspectionEncoding.encode(decomposed)
    let decoded = try JSONDecoder().decode(SourceDocument.self, from: bytes)
    #expect(Array(decoded.text.utf8) == [101, 204, 129])
}

@Test func expansionOriginsRetainDefinitionAndInvocationRevisions() throws {
    let invocation = SourceDocument(key: .init(documentID: "formula", revision: 2), text: "\\f", profile: .katex019)
    let definition = SourceDocument(key: .init(documentID: "macros", revision: 3), text: "x", profile: .katex019)
    let archive = SourceArchive(primary: invocation, definitions: [definition])
    let origin = try NotationOrigin(spans: [invocation.span(0..<2)], expansions: [
        .init(macroName: "\\f", invocation: invocation.span(0..<2), definition: definition.span(0..<1))
    ])
    try archive.validate(budgets: .init())
    try archive.validate(origin)
    #expect(origin.expansions[0].definition?.source.revision == 3)
    #expect(throws: ContractError.self) { try SourceArchive(primary: invocation).validate(origin) }
    #expect(throws: ContractError.limitExceeded("sourceBytes")) {
        try archive.validate(budgets: .init(sourceBytes: 2))
    }
}

@Test func firstSlicePreservesFractionRadicalScriptsAndOperatorLimits() throws {
    let fraction = try ContractFixtures.notation(fixtureID: "g00-f03")
    let sum = try ContractFixtures.notation(fixtureID: "g00-f05")
    #expect(fraction.draft.mode == .display)
    #expect(fraction.draft.nodes.count == 12)
    #expect(fraction.draft.nodes[8].kind == .atom(text: "+", role: .symbol, atomClass: .binary, variant: .normal))
    #expect(sum.draft.nodes[2].kind == .largeOperator(symbolID: "sum", text: "∑", limits: .display))
    #expect(sum.draft.nodes[1].kind == .scripts(base: .init(rawValue: 2), lower: .init(rawValue: 3),
                                             upper: .init(rawValue: 8), placement: .operatorDefault))
    #expect(sum.draft.producer == .manualContractFixture(id: "g00-f05.notation.v1"))
    for document in [fraction, sum] {
        let bytes = try InspectionEncoding.encode(document)
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: bytes) == document)
        #expect(try InspectionEncoding.encode(document) == bytes)
    }
}

@Test func notationAdmissionRejectsDanglingSharedCyclicAndUnreachableNodes() throws {
    let document = try ContractFixtures.notation(fixtureID: "g00-f03")
    #expect(throws: ContractError.self) {
        try ValidatedNotationDocument(changed(document, root: .init(rawValue: 999)))
    }
    let root = document.draft.nodes[0]
    for child in [root.id, NodeID(rawValue: 999), NodeID(rawValue: 1)] {
        var nodes = document.draft.nodes
        nodes[0] = .init(id: root.id,
            kind: .fraction(numerator: .init(rawValue: 1), denominator: child, style: .inherited, bar: true),
            origin: root.origin)
        #expect(throws: ContractError.self) { try ValidatedNotationDocument(changed(document, nodes: nodes)) }
    }
    var nodes = document.draft.nodes
    nodes.append(.init(id: .init(rawValue: 100), kind: .atom(text: "z", role: .identifier, atomClass: .ordinary, variant: .italic), origin: root.origin))
    #expect(throws: ContractError.self) { try ValidatedNotationDocument(changed(document, nodes: nodes)) }
    #expect(throws: ContractError.limitExceeded("depth")) {
        try ValidatedNotationDocument(document.draft, budgets: .init(depth: 2))
    }
}

@Test func decodingCannotBypassStructuralAdmissionOrSchemaVersion() throws {
    let bytes = try InspectionEncoding.encode(ContractFixtures.notation(fixtureID: "g00-f05"))
    var object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    var draft = try #require(object["draft"] as? [String: Any])
    draft["root"] = 999
    object["draft"] = draft
    let broken = try JSONSerialization.data(withJSONObject: object)
    #expect(throws: ContractError.self) { try JSONDecoder().decode(ValidatedNotationDocument.self, from: broken) }
    object["schemaVersion"] = 2
    let future = try JSONSerialization.data(withJSONObject: object)
    #expect(throws: ContractError.self) { try JSONDecoder().decode(ValidatedNotationDocument.self, from: future) }
}

@Test func registryDeclarationsAreExplicitAndDoNotClaimImplementation() throws {
    let registry = try RegistrySnapshot.firstSlice()
    #expect(registry.command(named: "\\frac")?.requiredMathArguments == 2)
    #expect(registry.command(named: "\\sqrt")?.optionalMathArguments == 1)
    #expect(registry.command(named: "\\sum")?.recipe == .largeOperator)
    #expect(registry.command(named: "\\Fraction") == nil)
    #expect(registry.symbol(for: "1")?.role == .number)
    #expect(registry.symbol(for: "x")?.role == .identifier)
    #expect(registry.symbol(for: "\\sum")?.limits == .display)
    for feature in registry.manifest.features {
        #expect(feature.parse == .notImplemented)
        #expect(feature.normalization == .notImplemented)
        #expect(feature.compatibilityLayout == .notImplemented)
        #expect(feature.openTypeLayout == .notImplemented)
        #expect(feature.coreExport == .notImplemented)
        #expect(feature.quartz == .notImplemented)
    }
    var object = try #require(JSONSerialization.jsonObject(with: RegistrySnapshot.firstSliceManifestData()) as? [String: Any])
    var commands = try #require(object["commands"] as? [[String: Any]])
    commands.append(commands[0]); object["commands"] = commands
    let duplicate = try JSONDecoder().decode(RegistryManifest.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(throws: ContractError.self) { try RegistrySnapshot(identity: registry.identity, manifest: duplicate) }
}

@Test func geometryRetainsAdvanceAndOverhangSeparatelyAndRejectsNonfiniteValues() throws {
    #expect(throws: ContractError.self) { try DrawingPoints(.infinity) }
    #expect(throws: ContractError.self) { try EmLength(.nan) }
    let rect = try MathRect(origin: .init(x: DrawingPoints(-2), y: DrawingPoints(-4)),
                            width: DrawingPoints(15), height: DrawingPoints(20))
    let metrics = try FormulaMetrics(advance: DrawingPoints(10), ascent: DrawingPoints(16),
                                     descent: DrawingPoints(4), mathAxis: DrawingPoints(3), inkBounds: rect)
    #expect(metrics.advance.value == 10)
    #expect(metrics.inkBounds.origin.x.value == -2)
    #expect(metrics.inkBounds.width.value == 15)
    #expect(throws: ContractError.self) {
        try MathRect(origin: rect.origin, width: DrawingPoints(-1), height: .zero)
    }
}

@Test func drawingFixtureHasExactIdentityAndNoSourceLayoutClaim() throws {
    let list = try ContractFixtures.glyphRuleDisplayList()
    #expect(list.producer == .manualContractFixture(id: "E00.glyph-rule.v1"))
    #expect(list.knownNodes.isEmpty)
    #expect(list.resources.fonts[0].postScriptName == "KaTeX_Main-Regular")
    #expect(list.resources.fonts[0].binarySHA256.hex == "d0332f52868370fd83ae7fa46470f90c8f2eab2fcf12bc4f88080b340c95a830")
    let bytes = try InspectionEncoding.encode(list)
    #expect(try JSONDecoder().decode(DisplayList.self, from: bytes) == list)
}

@Test func drawAdmissionRejectsStateLeaksMissingFontsAndNotdefGlyphs() throws {
    let list = try ContractFixtures.glyphRuleDisplayList()
    func make(_ operations: [DisplayOperation]) throws -> DisplayList {
        try .init(profile: list.profile, resources: list.resources, metrics: list.metrics,
                  producer: list.producer, operations: operations)
    }
    #expect(throws: ContractError.self) { try make([.popState]) }
    #expect(throws: ContractError.self) { try make([.pushState]) }
    for (font, glyph) in [("missing", UInt16(20)), (list.resources.fonts[0].id.rawValue, 0),
                          (list.resources.fonts[0].id.rawValue, 286)] {
        let run = try GlyphRun(font: .init(rawValue: font), pointSize: DrawingPoints(20),
            glyphs: [.init(glyph: .init(rawValue: glyph), position: .init(x: .zero, y: .zero))], node: nil)
        #expect(throws: ContractError.self) { try make([.glyphs(run)]) }
    }
    #expect(throws: ContractError.self) {
        try make([.fillPath([.line(.init(x: .zero, y: .zero))], node: nil)])
    }
}

@Test func requestEqualityIncludesExactSourceEvenWhenCallerReusesRevisionKey() throws {
    let document = try ContractFixtures.notation(fixtureID: "g00-f03")
    let request = try CompileRequest(sources: document.draft.sources, registry: document.draft.registry, mode: .display)
    let changedSource = SourceDocument(key: document.draft.sources.primary.key, text: "changed", profile: .katex019)
    let other = try CompileRequest(sources: .init(primary: changedSource), registry: document.draft.registry, mode: .display)
    #expect(request != other)
}

@Test func observationsRejectStaleRequestsAndUnsupportedComparisonClaims() throws {
    let document = try ContractFixtures.notation(fixtureID: "g00-f03")
    let request = try CompileRequest(sources: document.draft.sources, registry: document.draft.registry, mode: .display)
    let token = RequestToken(id: "request-1", generation: 1)
    let observation = try EngineObservation(token: token, request: request, compile: .notRun,
        native: .notImplemented, core: nil, comparison: .notRun)
    #expect(observation.native == .notImplemented)
    #expect(observation.comparison == .notRun)
    let bytes = try InspectionEncoding.encode(observation)
    #expect(try JSONDecoder().decode(EngineObservation.self, from: bytes) == observation)
    #expect(throws: ContractError.invalid("A manual notation fixture is not source compilation")) {
        try EngineObservation(token: token, request: request, compile: .compiled(document),
                              native: .notImplemented, core: nil, comparison: .notRun)
    }
    #expect(throws: ContractError.self) {
        try EngineObservation(token: token, request: request, compile: .notRun,
                              native: .notImplemented, core: nil, comparison: .passed)
    }
    let inline = try CompileRequest(sources: request.sources, registry: request.registry, mode: .inline)
    #expect(throws: ContractError.invalid("Compile result belongs to a different request")) {
        try EngineObservation(token: token, request: inline, compile: .compiled(document),
                              native: .notImplemented, core: nil, comparison: .notRun)
    }
}

@Test func layoutResultsRetainExactResourcesAndCannotChangeProfileOnDecode() throws {
    let notation = try ContractFixtures.notation(fixtureID: "g00-f03")
    let fixed = try ContractFixtures.glyphRuleDisplayList()
    let request = try LayoutRequest(notation: notation, profile: .katex019,
                                   nominalSize: DrawingPoints(20), resources: fixed.resources)
    let linked = try DisplayList(profile: fixed.profile, resources: fixed.resources, metrics: fixed.metrics,
        producer: fixed.producer, operations: fixed.operations, knownNodes: Set(notation.draft.nodes.map(\.id)))
    let result = try LayoutResult(request: request, displayList: linked)
    let bytes = try InspectionEncoding.encode(result)
    #expect(try JSONDecoder().decode(LayoutResult.self, from: bytes) == result)
    let encodedRequest = try InspectionEncoding.encode(request)
    let requestObject = try #require(JSONSerialization.jsonObject(with: encodedRequest) as? [String: Any])
    #expect(requestObject["equationWidth"] == nil)
    #expect(try JSONDecoder().decode(LayoutRequest.self, from: encodedRequest) == request)
    let differentProfile = try LayoutRequest(notation: notation, profile: .openTypeV1,
        nominalSize: DrawingPoints(20), resources: fixed.resources)
    #expect(throws: ContractError.self) { try LayoutResult(request: differentProfile, displayList: linked) }
    #expect(throws: ContractError.self) { try LayoutResult(request: request, displayList: fixed) }
}
