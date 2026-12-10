import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog

/// Structural constructor controls only: the synthetic compiler tag below is
/// deliberately not evidence that a TeX compiler or native pipeline ran.
private func rawGuardDraft(attributes: [RawDataAttribute]? = nil, value: String = "p=50%",
                           profile: SourceProfile = RawDataContract.sourceProfile) throws -> NotationDraft {
    let key = SourceKey(documentID: "E23.raw-structural-control", revision: 1)
    let source = SourceDocument(key: key, text: #"\htmlData{p=50%}{x}"#, profile: profile)
    let annotation = RawDataAnnotation(invocation: .init(source: key, start: 0, end: 9),
        rawArgument: .init(source: key, start: 9, end: 16), rawContent: .init(source: key, start: 10, end: 15),
        value: value, attributes: try attributes ?? [.init(name: "data-p", value: "50%")])
    let body = NotationNode(id: .init(rawValue: 1), kind: .atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic),
        origin: .init(spans: [.init(source: key, start: 17, end: 18)]))
    let wrapper = NotationNode(id: .init(rawValue: 2), kind: .row([body.id]),
        origin: .init(spans: [.init(source: key, start: 0, end: 19)], recipeID: RawDataContract.wrapperRecipeID),
        rawDataAnnotation: annotation)
    return try .init(sources: .init(primary: source), registry: RawDataContract.sourceRegistry, mode: .inline,
        producer: .compatibilityCompiler(revision: RawDataContract.compilerProducer), root: wrapper.id,
        nodes: [body, wrapper], atomContractRevision: FeatureContract.revision)
}


@Test func rawDataOutputKeysRemainByteDistinctAndUnsafeDOMNamesAreRefused() throws {
    let a = try RawDataAttribute(name: "data-é", value: "one")
    let b = try RawDataAttribute(name: "data-e\u{301}", value: "two")
    #expect(a != b && Set([a, b]).count == 2)
    _ = try ValidatedNotationDocument( rawGuardDraft(attributes: [a, b]))
    #expect(throws: (any Error).self) { try ValidatedNotationDocument( rawGuardDraft(attributes: [a, a])) }
    for name in ["style", "data-a b", "data-x=", "data-\u{0000}", "data-\""] {
        #expect(throws: (any Error).self) { try RawDataAttribute(name: name, value: "inert") }
    }
}

@Test func rawDataForgedContextAndAggregateMetadataCannotBypassAdmission() throws {
    #expect(throws: (any Error).self) {
        try ValidatedNotationDocument( rawGuardDraft(profile: .katex0191))
    }
    #expect(throws: (any Error).self) {
        try ValidatedNotationDocument( rawGuardDraft(), budgets: .init(tokens: 3))
    }
    #expect(throws: (any Error).self) {
        try ValidatedNotationDocument( rawGuardDraft(value: String(repeating: "x", count: 20)),
            budgets: .init(sourceBytes: 19))
    }
}
