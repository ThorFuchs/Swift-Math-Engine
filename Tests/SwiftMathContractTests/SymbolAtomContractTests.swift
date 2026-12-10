import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog

private func symbolContractDraft(revision: String? = SymbolAtomContract.revision,
                                 text: String = "≤", atomClass: AtomClass = .relation) throws -> NotationDraft {
    let source = SourceDocument(key: .init(documentID: "E08.structural-fixture", revision: 1), text: text, profile: .katex019)
    return .init(sources: .init(primary: source), registry: try RegistrySnapshot.greek123Identity,
        mode: .inline, producer: .manualContractFixture(id: "E08 schema only; no source/native claim"), root: .init(rawValue: 0),
        nodes: [.init(id: .init(rawValue: 0), kind: .atom(text: text, role: .symbol, atomClass: atomClass, variant: .normal),
            origin: .init(spans: [try source.span(0..<text.utf8.count)]), compatibilityFace: .mainRegular)], atomContractRevision: revision)
}

@Test func symbolExtensionIsExplicitAndDoesNotWidenGreekOrLegacyAdmission() throws {
    #expect(!KaTeXAtomFace.mainRegular.admits(text: "≤", role: .symbol, atomClass: .relation, variant: .normal))
    let doc = try ValidatedNotationDocument(symbolContractDraft())
    #expect(doc.schemaVersion == 3)
    #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
    #expect(throws: (any Error).self) { try ValidatedNotationDocument(symbolContractDraft(revision: nil)) }
    #expect(throws: (any Error).self) { try ValidatedNotationDocument(symbolContractDraft(revision: "unknown")) }
    #expect(throws: (any Error).self) { try ValidatedNotationDocument(symbolContractDraft(atomClass: .binary)) }
    #expect(throws: (any Error).self) { try ValidatedNotationDocument(symbolContractDraft(text: "≤≤")) }
}

@Test func symbolSchemaCannotBeForgedByChangingOnlyEncodedVersion() throws {
    let doc = try ValidatedNotationDocument(symbolContractDraft())
    var json = try #require(JSONSerialization.jsonObject(with: InspectionEncoding.encode(doc)) as? [String: Any])
    json["schemaVersion"] = 2
    #expect(throws: (any Error).self) { try JSONDecoder().decode(ValidatedNotationDocument.self, from: JSONSerialization.data(withJSONObject: json)) }
    json["schemaVersion"] = 3
    var draft = try #require(json["draft"] as? [String: Any]);draft.removeValue(forKey: "atomContractRevision");json["draft"] = draft
    #expect(throws: (any Error).self) { try JSONDecoder().decode(ValidatedNotationDocument.self, from: JSONSerialization.data(withJSONObject: json)) }
}

