import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog

private func greekDraft(_ text: String = "Γ", face: KaTeXAtomFace = .mainRegular,
                        variant: MathVariant = .normal) throws -> NotationDraft {
    let source = SourceDocument(key: .init(documentID: "E07.manual-contract", revision: 1), text: text, profile: .katex019)
    return .init(sources: .init(primary: source), registry: try RegistrySnapshot.ordinaryASCIIIdentity,
        mode: .display, producer: .manualContractFixture(id: "E07.face-contract"), root: .init(rawValue: 0),
        nodes: [.init(id: .init(rawValue: 0), kind: .atom(text: text, role: .identifier, atomClass: .ordinary, variant: variant),
                      origin: .init(spans: [try source.span(0..<text.utf8.count)]), compatibilityFace: face)])
}

@Test func greekFaceSchemaIsExplicitAndLegacyRegistryBytesStayFrozen() throws {
    for registry in [try RegistrySnapshot.firstSlice(), try .selected(), try .ordinaryASCII()] {
        #expect(registry.manifest.schemaVersion == 1 && registry.manifest.atomContractRevision == nil)
        #expect(registry.manifest.symbols.allSatisfy { $0.compatibilityFace == nil && $0.builtinAlias == nil })
        let encoded = try InspectionEncoding.encode(registry.manifest)
        #expect(!String(decoding: encoded, as: UTF8.self).contains("compatibilityFace"))
    }
    let document = try ValidatedNotationDocument(greekDraft())
    #expect(document.schemaVersion == 2)
    #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(document)) == document)
    var json = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(document)) as? [String: Any])
    json["schemaVersion"] = 1
    #expect(throws: (any Error).self) { try JSONDecoder().decode(ValidatedNotationDocument.self, from: JSONSerialization.data(withJSONObject: json)) }
}

@Test func greekFaceAdmissionKeepsFiniteScalarsVariantsAndAtomRoles() throws {
    #expect(KaTeXAtomFace.mathItalic.admits(text: "ϵ", role: .identifier, atomClass: .ordinary, variant: .italic))
    #expect(KaTeXAtomFace.mainItalic.admits(text: "Γ", role: .identifier, atomClass: .ordinary, variant: .italic))
    #expect(KaTeXAtomFace.amsRegular.admits(text: "ϰ", role: .identifier, atomClass: .ordinary, variant: .normal))
    for text in ["", "αβ", "Ж", "𝛼", "a", "Ω", "Ω"] {
        #expect(!KaTeXAtomFace.mathItalic.admits(text: text, role: .identifier, atomClass: .ordinary, variant: .italic))
    }
    #expect(throws: (any Error).self) { try ValidatedNotationDocument(greekDraft("Γ", face: .amsRegular)) }
    #expect(throws: (any Error).self) { try ValidatedNotationDocument(greekDraft("Ω", face: .mainRegular)) }
    #expect(throws: (any Error).self) { try ValidatedNotationDocument(greekDraft("α", face: .mathItalic)) }
    let draft = try greekDraft()
    let invalid = NotationDraft(sources: draft.sources, registry: draft.registry, mode: draft.mode, producer: draft.producer,
        root: draft.root, nodes: [.init(id: draft.root, kind: .row([]), origin: draft.nodes[0].origin, compatibilityFace: .mainRegular)])
    #expect(throws: (any Error).self) { try ValidatedNotationDocument(invalid) }
}

@Test func everyPinnedAliasRetainsActualSourceLineAndRejectsDefinitionTampering() throws {
    let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let source = try String(contentsOf: repository.appendingPathComponent("ThirdParty/KaTeX/Source/src/macros.ts"), encoding: .utf8)
    let lines = source.components(separatedBy: "\n")
    #expect(PinnedBuiltinDefinition.names.count == 25)
    for name in PinnedBuiltinDefinition.names {
        let definition = try PinnedBuiltinDefinition(macroName: name)
        let line = lines[definition.line - 1]
        let quotedName = String(decoding: try JSONEncoder().encode(name), as: UTF8.self)
        let quotedExpansion = String(decoding: try JSONEncoder().encode(definition.replacement.text), as: UTF8.self)
        #expect(line.contains(quotedName) && line.contains(quotedExpansion))
        #expect(try definition.replacement.slice(definition.definitionSpan) == definition.replacement.text)
        #expect(try JSONDecoder().decode(PinnedBuiltinDefinition.self, from: InspectionEncoding.encode(definition)) == definition)
        var json = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(definition)) as? [String: Any])
        json["line"] = definition.line + 1
        #expect(throws: (any Error).self) { try JSONDecoder().decode(PinnedBuiltinDefinition.self, from: JSONSerialization.data(withJSONObject: json)) }
    }
    let omega = try PinnedBuiltinDefinition(macroName: "\\varOmega")
    var aliasJSON = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(omega)) as? [String: Any])
    aliasJSON["text"] = "Ω" // Canonically equivalent to Ω in Swift String equality, different scalar.
    #expect(throws: (any Error).self) { try JSONDecoder().decode(PinnedBuiltinDefinition.self, from: JSONSerialization.data(withJSONObject: aliasJSON)) }
    for name in ["\\ALPHA", "\\Gammax", "\\newcommand", "\\alpha"] {
        #expect(throws: (any Error).self) { try PinnedBuiltinDefinition(macroName: name) }
    }
}

private func aliasDraft(_ count: Int) throws -> NotationDraft {
    let definition = try PinnedBuiltinDefinition(macroName: "\\varGamma")
    let text = String(repeating: definition.macroName, count: count)
    let source = SourceDocument(key: .init(documentID: "E07.alias-contract", revision: 7), text: text, profile: .katex019)
    var nodes: [NotationNode] = []
    for index in 0..<count {
        let span = try source.span((index * 9)..<((index + 1) * 9))
        nodes.append(.init(id: .init(rawValue: UInt32(index)), kind: .atom(text: "Γ", role: .identifier, atomClass: .ordinary, variant: .italic),
            origin: .init(spans: [span], expansions: [.init(macroName: definition.macroName, invocation: span, definition: nil, pinnedDefinition: definition)]),
            compatibilityFace: .mainItalic))
    }
    if count > 1 {
        nodes.append(.init(id: .init(rawValue: UInt32(count)), kind: .row(nodes.map(\.id)),
                           origin: .init(spans: [try source.span(0..<text.utf8.count)])))
    }
    return .init(sources: .init(primary: source), registry: try RegistrySnapshot.ordinaryASCIIIdentity, mode: .inline,
        producer: .manualContractFixture(id: "E07.alias-contract"), root: nodes.last!.id, nodes: nodes)
}

@Test func pinnedOriginsKeepCallerArchivesExactAndRequireRealInvocationBytes() throws {
    let draft = try aliasDraft(1), document = try ValidatedNotationDocument(draft)
    #expect(document.draft.sources.definitions.isEmpty)
    #expect(document.draft.sources == draft.sources)
    #expect(document.schemaVersion == 2)
    let definition = try #require(document.draft.nodes[0].origin.expansions[0].pinnedDefinition)
    #expect(definition.definitionSpan.source != draft.sources.primary.key)
    #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(document)) == document)
    let badSource = SourceDocument(key: draft.sources.primary.key, text: "\\varDelta", profile: .katex019)
    let bad = NotationDraft(sources: .init(primary: badSource), registry: draft.registry, mode: draft.mode,
        producer: draft.producer, root: draft.root, nodes: draft.nodes)
    #expect(throws: (any Error).self) { try ValidatedNotationDocument(bad) }
}

@Test func pinnedDefinitionBytesAndDistinctInvocationsAreBoundedGlobally() throws {
    let two = try aliasDraft(2)
    #expect(throws: (any Error).self) { try ValidatedNotationDocument(two, budgets: .init(expansionSteps: 1)) }
    #expect(throws: (any Error).self) {
        try ValidatedNotationDocument(aliasDraft(1), budgets: .init(sourceBytes: 9))
    }
    #expect(try ValidatedNotationDocument(two).schemaVersion == 2)
}

@Test func extendedRegistryRequiresMatchingVersionFaceAliasAndTarget() throws {
    var json = try #require(JSONSerialization.jsonObject(with: RegistrySnapshot.ordinaryASCIIManifestData()) as? [String: Any])
    var symbols = try #require(json["symbols"] as? [[String: Any]])
    var gamma = try #require(symbols.first { $0["input"] as? String == "A" })
    gamma["id"] = "E07.manual.Gamma"; gamma["input"] = "\\Gamma"; gamma["text"] = "Γ"
    gamma["variant"] = "normal"; gamma["compatibilityFace"] = "Main-Regular"
    symbols.append(gamma)
    var alias = gamma
    let definition = try PinnedBuiltinDefinition(macroName: "\\varGamma")
    alias["id"] = "E07.manual.varGamma"; alias["input"] = definition.macroName; alias["variant"] = "italic"
    alias["compatibilityFace"] = "Main-Italic"; alias["evidencePath"] = definition.path; alias["evidenceBlobSHA"] = definition.blobSHA
    alias["builtinAlias"] = try JSONSerialization.jsonObject(with: InspectionEncoding.encode(definition))
    symbols.append(alias); json["symbols"] = symbols
    json["schemaVersion"] = 2; json["atomContractRevision"] = GreekAtomContract.revision; json["revision"] = "E07.manual.registry-contract"
    func snapshot(_ value: [String: Any]) throws -> RegistrySnapshot {
        let manifest = try JSONDecoder().decode(RegistryManifest.self, from: JSONSerialization.data(withJSONObject: value))
        return try .init(identity: .init(revision: manifest.revision, digest: RegistrySnapshot.ordinaryASCIIIdentity.digest), manifest: manifest)
    }
    #expect(try snapshot(json).symbol(for: "\\varGamma")?.builtinAlias == definition)
    var oldVersion = json; oldVersion["schemaVersion"] = 1
    #expect(throws: (any Error).self) { try snapshot(oldVersion) }
    var missingTarget = json; missingTarget["symbols"] = symbols.filter { $0["input"] as? String != "\\Gamma" }
    #expect(throws: (any Error).self) { try snapshot(missingTarget) }
    var wrongFace = json; symbols[symbols.count - 1]["compatibilityFace"] = "Math-Italic"; wrongFace["symbols"] = symbols
    #expect(throws: (any Error).self) { try snapshot(wrongFace) }
}
