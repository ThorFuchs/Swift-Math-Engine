import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog

private func operatorDocument(_ text: String, _ make: (SourceDocument) throws -> [NotationNode],
                              revision: String = OperatorDelimiterContract.revision) throws -> ValidatedNotationDocument {
    let source = SourceDocument(key: .init(documentID: "E10.manual.structural", revision: 1), text: text, profile: .katex019)
    return try .init(.init(sources: .init(primary: source), registry: try RegistrySnapshot.fontsF2DotlessIdentity,
        mode: .inline, producer: .manualContractFixture(id: "E10 structural fixture; source/native notRun"),
        root: .init(rawValue: 0), nodes: make(source), atomContractRevision: revision))
}

@Test func operatorControlsPreserveDistinctOpAndOperatorNameRules() throws {
    let source = SourceDocument(key: .init(documentID: "control", revision: 1), text: "\\limits\\nolimits", profile: .katex019)
    let force = OperatorLimitControl(kind: .limits, span: try source.span(0..<7))
    let side = OperatorLimitControl(kind: .nolimits, span: try source.span(7..<16))
    let sum = OperatorIntent(definitionID: "\\sum")
    #expect(sum.usesLimits(in: .display) && !sum.usesLimits(in: .text))
    #expect(OperatorIntent(definitionID: "\\sum", controls: [force]).usesLimits(in: .text))
    #expect(!OperatorIntent(definitionID: "\\sum", controls: [force, side]).usesLimits(in: .display))
    #expect(!OperatorIntent(definitionID: "\\operatorname", controls: [force]).usesLimits(in: .display))
    let star = OperatorIntent(definitionID: "\\operatorname*", controls: [side])
    #expect(star.alwaysHandleSupSub && !star.limits && star.usesLimits(in: .display) && !star.usesLimits(in: .text))
    #expect(OperatorIntent(definitionID: "\\operatorname*", controls: [force]).usesLimits(in: .text))
    #expect(OperatorIntent(definitionID: "\\smallint").definition?.growsInDisplay == false)
    #expect(OperatorIntent(definitionID: "\\intop").definition?.defaultLimits == true)
    #expect(OperatorIntent(definitionID: "\\int").definition?.defaultLimits == false)
}

@Test func newOperatorMetadataIsVersionedAndOldEncodingOmitsIt() throws {
    let doc = try operatorDocument("\\sum\\limits") { source in
        [.init(id: .init(rawValue: 0), kind: .largeOperator(symbolID: "\\sum", text: "∑", limits: .display),
            origin: .init(spans: [try source.span(0..<11)]),
            operatorIntent: .init(definitionID: "\\sum", controls: [.init(kind: .limits, span: try source.span(4..<11))]))]
    }
    #expect(doc.schemaVersion == 5)
    #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
    #expect(throws: (any Error).self) {
        try ValidatedNotationDocument(.init(sources: doc.draft.sources, registry: doc.draft.registry, mode: .inline,
            producer: doc.draft.producer, root: doc.draft.root, nodes: doc.draft.nodes, atomContractRevision: FontStyleContract.revision))
    }
    let old = NotationNode(id: .init(rawValue: 0), kind: .row([]), origin: .init(spans: [.init(source: doc.draft.sources.primary.key, start: 0, end: 0)]))
    let fields = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(old)) as? [String: Any])
    for key in ["operatorIntent", "delimiterIntent", "fenceIntent", "operatorNameAtom", "glueIntent"] { #expect(fields[key] == nil) }
}

@Test func limitControlsAuthenticateSourceBytesAndCannotBeReordered() throws {
    func nodes(_ source: SourceDocument, swapped: Bool) throws -> [NotationNode] {
        let controls = [OperatorLimitControl(kind: .limits, span: try source.span(4..<11)),
            OperatorLimitControl(kind: .nolimits, span: try source.span(11..<20))]
        return [.init(id: .init(rawValue: 0), kind: .largeOperator(symbolID: "\\sum", text: "∑", limits: .display),
            origin: .init(spans: [try source.span(0..<20)]), operatorIntent: .init(definitionID: "\\sum", controls: swapped ? Array(controls.reversed()) : controls))]
    }
    _ = try operatorDocument("\\sum\\limits\\nolimits") { try nodes($0, swapped: false) }
    #expect(throws: (any Error).self) { try operatorDocument("\\sum\\limits\\nolimits") { try nodes($0, swapped: true) } }
    #expect(throws: (any Error).self) { try operatorDocument("\\sum\\xxxxxx\\nolimits") { try nodes($0, swapped: false) } }
}

@Test func fenceMarkersRemainOwnedThroughGroupsAndRejectCrossFenceCapture() throws {
    func nodes(_ source: SourceDocument, foreign: Bool) throws -> [NotationNode] {
        let origin = NotationOrigin(spans: [try source.span(0..<0)])
        let root = NodeID(rawValue: 0), left = NodeID(rawValue: 1), body = NodeID(rawValue: 2), right = NodeID(rawValue: 3), middle = NodeID(rawValue: 4)
        func delimiter(_ id: NodeID, _ token: String, _ side: DelimiterSide, _ cls: AtomClass) -> NotationNode {
            .init(id: id, kind: .atom(text: OperatorDelimiterContract.delimiterDefinition(id: token)!.logicalText,
                role: .symbol, atomClass: cls, variant: .normal), origin: origin,
                delimiterIntent: .init(definitionID: token, side: side, atomClass: cls,
                    size: .automatic(fence: foreign && side == .middle ? body : root, participatesInSizing: side != .middle)))
        }
        return [.init(id: root, kind: .row([left, body, right]), origin: origin, fontScope: .bold,
                fenceIntent: .init(left: left, body: body, right: right)),
            delimiter(left, "(", .left, .open), .init(id: body, kind: .group(middle), origin: origin),
            delimiter(right, ")", .right, .close), delimiter(middle, "|", .middle, .relation)]
    }
    let doc = try operatorDocument("") { try nodes($0, foreign: false) }
    #expect(doc.draft.nodes[2].kind == .group(.init(rawValue: 4)))
    #expect(throws: (any Error).self) { try operatorDocument("") { try nodes($0, foreign: true) } }
    let fixed = DelimiterIntent(definitionID: ".", side: .fixed, atomClass: .ordinary, size: .fixed(command: "\\big", size: 1))
    let automatic = DelimiterIntent(definitionID: ".", side: .left, atomClass: .open, size: .automatic(fence: .init(rawValue: 0), participatesInSizing: true))
    #expect(fixed.definition?.logicalText == "" && fixed.nullPolicy == .zero && automatic.nullPolicy == .texNullSpace)
}

@Test func finiteSelectionsRejectUnknownAndMixedResourceAuthorities() throws {
    let registry = try RegistrySnapshot.fontsF2Dotless(), font = try registry.fontStyleSelection()
    let selected = try OperatorDelimiterSelection(registry: registry.identity, fontStyle: font,
        operatorIDs: ["\\sum"], delimiterIDs: ["("], fixedCommands: ["\\bigl"], glyphRecipeIDs: [])
    #expect(try JSONDecoder().decode(OperatorDelimiterSelection.self, from: InspectionEncoding.encode(selected)) == selected)
    #expect(throws: (any Error).self) { try registry.operatorDelimiterSelection() }
    #expect(throws: (any Error).self) { try OperatorDelimiterSelection(registry: registry.identity, fontStyle: font,
        operatorIDs: ["\\futurePrivateOperator"], delimiterIDs: [], fixedCommands: [], glyphRecipeIDs: []) }
    #expect(throws: (any Error).self) { try OperatorDelimiterSelection(registry: RegistrySnapshot.fontsF1DotlessIdentity,
        fontStyle: font, operatorIDs: [], delimiterIDs: [], fixedCommands: [], glyphRecipeIDs: []) }
}

@Test func finiteOperatorExpansionsAuthenticateInvocationDefinitionAndBudget() throws {
    let definition = try OperatorBuiltinDefinition(macroName: "\\limsup")
    #expect(definition.line == 760 && definition.replacement.text == "\\DOTSB\\operatorname*{lim\\,sup}")
    let source = SourceDocument(key: .init(documentID: "E10.operator-origin", revision: 1), text: "\\limsup", profile: .katex019)
    let origin = NotationOrigin(spans: [try source.span(0..<7)], expansions: [
        .init(macroName: "\\limsup", invocation: try source.span(0..<7), definition: nil, operatorDefinition: definition)])
    try SourceArchive(primary: source).validate(origin)
    let draft = NotationDraft(sources: .init(primary: source), registry: try RegistrySnapshot.fontsF2DotlessIdentity,
        mode: .inline, producer: .manualContractFixture(id: "finite provenance only; no parser/native claim"), root: .init(rawValue: 0),
        nodes: [.init(id: .init(rawValue: 0), kind: .row([]), origin: origin)], atomContractRevision: OperatorDelimiterContract.revision)
    _ = try ValidatedNotationDocument(draft, budgets: .init(expansionSteps: 4))
    #expect(throws: (any Error).self) { try ValidatedNotationDocument(draft, budgets: .init(expansionSteps: 3)) }
    var json = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(definition)) as? [String: Any])
    json["line"] = 761
    #expect(throws: (any Error).self) { try JSONDecoder().decode(OperatorBuiltinDefinition.self, from: JSONSerialization.data(withJSONObject: json)) }
    #expect(throws: (any Error).self) { try OperatorBuiltinDefinition(macroName: "\\def") }
    let old = ExpansionOrigin(macroName: "observation", invocation: try source.span(0..<7), definition: nil)
    let fields = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(old)) as? [String: Any])
    #expect(fields["operatorDefinition"] == nil)
}

@Test func selectedNameRecipesKeepSubstitutionAndPhysicalPlanesFinite() throws {
    let hyphen = try #require(OperatorDelimiterContract.nameGlyph(key: .init(sourceText: "−", normalizedText: "-", face: .mainRegular)))
    #expect(hyphen.metricScalar == 0x2212 && hyphen.physicalScalar == 45 && hyphen.metricPolicy == .operatorNameSubstitution)
    #expect(OperatorDelimiterContract.nameGlyph(key: .init(sourceText: "−", normalizedText: "-", face: .mainBold)) == nil)
    #expect(OperatorDelimiterContract.glyphRecipes.count == 331)
    #expect(Set(OperatorDelimiterContract.glyphRecipes.map { "\($0.physicalFace.rawValue)/\($0.physicalScalar)" }).count == 321)
    let registry = try RegistrySnapshot.fontsF2Dotless()
    #expect(registry.operatorNameGlyph(sourceText: "−", normalizedText: "-", face: .mainRegular) == nil)
    let source = SourceDocument(key: .init(documentID: "E10.name.physical", revision: 1), text: "−", profile: .katex019)
    let owner = NodeID(rawValue: 0), leaf = NodeID(rawValue: 1), origin = NotationOrigin(spans: [try source.span(0..<3)])
    let draft = NotationDraft(sources: .init(primary: source), registry: registry.identity, mode: .inline,
        producer: .manualContractFixture(id: "name source/physical authority only; no source/native execution"), root: owner,
        nodes: [.init(id: owner, kind: .row([leaf]), origin: origin, operatorIntent: .init(definitionID: "\\operatorname")),
            .init(id: leaf, kind: .atom(text: "−", role: .symbol, atomClass: .ordinary, variant: .normal), origin: origin,
                operatorNameAtom: .init(sourceText: "−", normalizedText: "-", owner: owner, glyphRecipeID: hyphen.id))],
        atomContractRevision: OperatorDelimiterContract.revision)
    let document = try ValidatedNotationDocument(draft)
    #expect(document.schemaVersion == 5)
}

@Test func explicitOperatorSelectorsKeepFontAuthorityAndHistoricalHelpersSeparate() throws {
    let s1 = try RegistrySnapshot.operatorsAndFunctions(), combined = try RegistrySnapshot.operatorsAndDelimiters()
    let previous = try RegistrySnapshot.fontsF2Dotless()
    #expect(s1.identity != previous.identity && combined.identity != s1.identity)
    #expect(s1.manifest.schemaVersion == 5 && combined.manifest.schemaVersion == 5)
    #expect(s1.operatorDefinition(for: "\\sin")?.logicalText == "sin")
    #expect(previous.operatorDefinition(for: "\\sin") == nil)
    #expect(s1.delimiterDefinition(for: "(") == nil && combined.delimiterDefinition(for: "(")?.logicalText == "(")
    #expect(s1.fixedDelimiterCommand(for: "\\Biggl") == nil && combined.fixedDelimiterCommand(for: "\\Biggl")?.size == 4)
    let a = try s1.operatorDelimiterSelection(), b = try combined.operatorDelimiterSelection()
    #expect(a.operatorIDs.count == 89 && a.glyphRecipeIDs.count == 222 && a.delimiterIDs.isEmpty)
    #expect(b.operatorIDs.count == 89 && b.delimiterIDs.count == 53 && b.fixedCommands.count == 16 && b.glyphRecipeIDs.count == 331)
    #expect(a.fontStyle.recipeIDs == previous.manifest.fontStyle?.recipeIDs && a.fontStyle.recipeIDs == b.fontStyle.recipeIDs)
}
