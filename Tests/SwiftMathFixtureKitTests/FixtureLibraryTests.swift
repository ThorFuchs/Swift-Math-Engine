import Foundation
import Testing
import SwiftMathModel
@testable import SwiftMathFixtureKit

private struct LibraryControl {
    var snapshot: [String: Any]
    var outline: [String: Any]
    var descriptor: [String: Any]
    let card: Data
    init() throws {
        let old = try FixtureCatalog.load(), admission = try FixtureCatalogAdmission.current()
        func json<T: Encodable>(_ value: T) throws -> Any { try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) }
        snapshot = ["schemaVersion": 2, "catalogVersion": "model-control.1", "reference": try json(old.reference),
                    "fixtures": try json(old.groups.flatMap(\.fixtures))]
        let groups: [[String: Any]] = old.groups.map {
            ["id": $0.id, "title": $0.title, "subtitle": $0.subtitle, "gate": $0.gate, "fixtureIDs": $0.fixtures.map(\.id)]
        }
        outline = ["schemaVersion": 1, "projectionVersion": "model-outline.1", "catalogVersion": "model-control.1",
                   "collections": [["id": "baseline", "title": "Baseline", "groups": groups]]]
        // Fake source-rejection records exercise envelope guards only, with no
        // source acceptance, native execution or public engine admission claim.
        let font = try FontResource(id: FontID(rawValue: "model-control"), binarySHA256: SHA256Digest(String(repeating: "2", count: 64)),
            faceIndex: 0, postScriptName: "ModelControl", glyphCount: 1, unitsPerEm: 1000)
        let closure = try FontClosure(resolution: .pinnedContractFixture(id: "model-control", pinSHA256: SHA256Digest(String(repeating: "3", count: 64))), fonts: [font])
        card = try JSONSerialization.data(withJSONObject: [
            "implementationSHA": String(repeating: "a", count: 40), "operationCheckpointSHA": String(repeating: "b", count: 40),
            "catalogSHA256": admission.catalogSHA256, "registry": ["revision": "model-control", "digest": String(repeating: "1", count: 64)],
            "budgets": try json(EngineBudgets()), "layoutProfile": "RhoeTeXAuthoring.v2",
            "compilerProducer": "model-control", "providerProducer": "model-control", "layoutProducer": "model-control",
            "rendererRevision": "model-control", "resources": try json(closure)
        ], options: [.sortedKeys])
        descriptor = ["revision": "model-admission.1", "catalogVersion": "model-control.1", "catalogSHA256": "pending",
                      "projectionVersion": "model-outline.1", "projectionSHA256": "pending",
                      "baselineCatalogVersion": old.catalogVersion, "baselineCatalogSHA256": admission.catalogSHA256,
                      "implementationSHA": String(repeating: "a", count: 40), "operationCheckpointSHA": String(repeating: "b", count: 40),
                      "nativeCards": ["control": NativeEvidenceDigest.bytes(card)]]
    }
    func bytes(_ value: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) }
    func load(rehash: Bool = true, preserving parent: FixtureLibrary? = nil) throws -> FixtureLibrary {
        var d = descriptor
        if rehash {
            d["catalogSHA256"] = NativeEvidenceDigest.bytes(try bytes(snapshot))
            d["projectionSHA256"] = NativeEvidenceDigest.bytes(try bytes(outline))
        }
        return try FixtureLibrary(snapshotData: bytes(snapshot), outlineData: bytes(outline), admissionData: bytes(d), preserving: parent)
    }
    mutating func changeFirstGroup(_ change: (inout [String: Any]) -> Void) {
        var collections = outline["collections"] as! [[String: Any]], groups = collections[0]["groups"] as! [[String: Any]]
        change(&groups[0]); collections[0]["groups"] = groups; outline["collections"] = collections
    }
}

@Test func childLibraryRequiresAndConservesAll168ParentObjects() throws {
    let parent = try FixtureLibrary.loadReview()
    var control = try LibraryControl()
    func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as! [String: Any]
    }
    control.snapshot = try object(parent.snapshot)
    control.outline = try object(parent.outline)
    control.snapshot["catalogVersion"] = "model-child-only.2"
    control.outline["catalogVersion"] = "model-child-only.2"
    control.outline["projectionVersion"] = "model-child-outline-only.2"
    control.descriptor["catalogVersion"] = "model-child-only.2"
    control.descriptor["projectionVersion"] = "model-child-outline-only.2"
    control.descriptor["parent"] = try object(FixtureLibraryParent(parent.identity))
    #expect(throws: CatalogError.self) { try control.load() }
    let child = try control.load(preserving: parent)
    #expect(child.snapshot.fixtures.count == 168)
    #expect(child.identity.parent == FixtureLibraryParent(parent.identity))
    #expect(try object(parent.identity)["parent"] == nil) // Old identity encoding is unchanged.
    var changedGroup = control
    changedGroup.changeFirstGroup { $0["title"] = "changed historical title" }
    #expect(throws: CatalogError.self) { try changedGroup.load(preserving: parent) }
    var duplicateGroup = control
    var collections = duplicateGroup.outline["collections"] as! [[String: Any]]
    var groups = collections[0]["groups"] as! [[String: Any]]
    groups.append(groups[0]); collections[0]["groups"] = groups
    duplicateGroup.outline["collections"] = collections
    #expect(throws: CatalogError.self) { try duplicateGroup.load(preserving: parent) }
    var badParent = control.descriptor["parent"] as! [String: Any]
    badParent["catalogSHA256"] = String(repeating: "c", count: 64)
    control.descriptor["parent"] = badParent
    #expect(throws: CatalogError.self) { try control.load(preserving: parent) }
    control.descriptor["parent"] = try object(FixtureLibraryParent(parent.identity))
    let originalIDs = Set(try FixtureCatalog.load().groups.flatMap(\.fixtures).map(\.id))
    var fixtures = control.snapshot["fixtures"] as! [[String: Any]]
    let index = try #require(fixtures.firstIndex { !originalIDs.contains($0["id"] as! String) })
    fixtures[index]["source"] = (fixtures[index]["source"] as! String) + "x"
    control.snapshot["fixtures"] = fixtures
    #expect(throws: CatalogError.self) { try control.load(preserving: parent) }
}

@Test func versionedLibraryConservesBaselineAndScopesSelection() throws {
    let library = try LibraryControl().load(), baseline = try FixtureCatalog.load()
    #expect(library.snapshot.fixtures.count == 136)
    #expect(try library.group(id: "g09").fixtures.map(\.id) == baseline.groups.first { $0.id == "g09" }?.fixtures.map(\.id))
    #expect(library.restoredGroupID("g09", catalogVersion: "model-control.1", projectionVersion: "model-outline.1") == "g09")
    #expect(library.restoredGroupID("g09", catalogVersion: baseline.catalogVersion, projectionVersion: "model-outline.1") == "g00")
    #expect(library.restoredGroupID("removed", catalogVersion: "model-control.1", projectionVersion: "model-outline.1") == "g00")
    #expect(try library.membershipSHA256(groupID: "g09") != library.membershipSHA256(groupID: "g10"))
}

@Test func versionedLibraryRejectsChangedHistoricalObjectsEvenWithNewHash() throws {
    var control = try LibraryControl(), fixtures = control.snapshot["fixtures"] as! [[String: Any]]
    fixtures[0]["note"] = "Changed old meaning"; control.snapshot["fixtures"] = fixtures
    #expect(throws: CatalogError.self) { try control.load() }
}

@Test func newFixtureCannotDuplicateOldExactSourceAndMode() throws {
    var control = try LibraryControl(), fixtures = control.snapshot["fixtures"] as! [[String: Any]]
    var duplicate = fixtures[0]; duplicate["id"] = "new-copy"
    fixtures.append(duplicate); control.snapshot["fixtures"] = fixtures
    control.changeFirstGroup { group in
        var ids = group["fixtureIDs"] as! [String]; ids.append("new-copy"); group["fixtureIDs"] = ids
    }
    #expect(throws: CatalogError.self) { try control.load() }
}

@Test func oneFixtureCanBeReferencedByDifferentCollections() throws {
    var control = try LibraryControl(), collections = control.outline["collections"] as! [[String: Any]]
    let original = (collections[0]["groups"] as! [[String: Any]])[0]
    var shortcut = original; shortcut["id"] = "start"; shortcut["fixtureIDs"] = ["g00-f01"]
    collections.append(["id": "curated", "title": "Start here", "groups": [shortcut]])
    control.outline["collections"] = collections
    let library = try control.load()
    #expect(try library.group(id: "start").fixtures[0].id == "g00-f01")
    #expect(library.snapshot.fixtures.count == 136)
}

@Test func versionedLibraryRejectsUnreviewedBytesAndPin() throws {
    var control = try LibraryControl()
    #expect(throws: CatalogError.self) { try control.load(rehash: false) }
    var pin = control.snapshot["reference"] as! [String: Any]; pin["commit"] = String(repeating: "a", count: 40)
    control.snapshot["reference"] = pin
    #expect(throws: CatalogError.self) { try control.load() }
}

@Test func versionedLibraryRejectsDuplicateDanglingOversizedAndHiddenMembership() throws {
    for violation in ["duplicate", "dangling", "oversized", "hidden"] {
        var control = try LibraryControl()
        control.changeFirstGroup { group in
            var ids = group["fixtureIDs"] as! [String]
            switch violation {
            case "duplicate": ids.append(ids[0])
            case "dangling": ids[0] = "unknown"
            case "oversized": ids = Array((try! FixtureCatalog.load()).groups.flatMap(\.fixtures).prefix(11).map(\.id))
            default: ids.removeLast()
            }
            group["fixtureIDs"] = ids
        }
        #expect(throws: CatalogError.self) { try control.load() }
    }
}

@Test func versionedReportRequiresWholeCurrentMembershipAndExactCard() throws {
    let control = try LibraryControl(), library = try control.load(), group = try library.group(id: "g00")
    let rows = try group.fixtures.enumerated().map { index, fixture in
        let request = try CompileRequest(sources: SourceArchive(primary: SourceDocument(
            key: SourceKey(documentID: fixture.id, revision: 0), text: fixture.source, profile: .katex019)),
            registry: RegistryIdentity(revision: "model-control", digest: SHA256Digest(String(repeating: "1", count: 64))),
            mode: fixture.displayMode ? .display : .inline)
        let token = RequestToken(id: "model-control-\(index)", generation: 0)
        let diagnostic = Diagnostic(code: .invalidSyntax, severity: .error, backend: .source,
            sourceProfile: .katex019, message: "Fake rejection for report guard test; no engine executed")
        return try NativeFixtureObservation(fixtureID: fixture.id, currentToken: token, currentRequest: request,
            reference: ReferenceResult(state: .rejected, version: "0.19.0"),
            execution: NativeExecutionEvidence(token: token, request: request, compilation: .completed(.rejected([diagnostic]))))
    }
    let report = try FixtureLibraryNativeReport(library: library, groupID: "g00", runtimeContext: "control",
                                               nativeCardData: control.card, observations: rows)
    try report.validate(library: library, nativeCardData: control.card)
    #expect(report.schemaVersion == 3 && report.comparison == .notRun)
    #expect(throws: CatalogError.self) { try FixtureLibraryNativeReport(library: library, groupID: "g00", runtimeContext: "control",
        nativeCardData: control.card, observations: Array(rows.dropLast())) }
    #expect(throws: CatalogError.self) { try FixtureLibraryNativeReport(library: library, groupID: "g00", runtimeContext: "other",
        nativeCardData: control.card, observations: rows) }
    let first = rows[0]
    func edited(_ text: String) throws -> CompileRequest {
        try CompileRequest(sources: SourceArchive(primary: SourceDocument(key: first.currentRequest.sources.primary.key,
            text: text, profile: .katex019)), registry: first.currentRequest.registry, mode: first.currentRequest.mode)
    }
    let composed = try edited("é"), decomposed = try edited("e\u{301}")
    #expect(composed.sources.primary.text == decomposed.sources.primary.text)
    #expect(composed != decomposed) // Existing SourceDocument already compares exact UTF-8.
    #expect(throws: ContractError.self) {
        try NativeFixtureObservation(fixtureID: first.fixtureID, currentToken: first.currentToken,
            currentRequest: decomposed, reference: first.reference,
            execution: NativeExecutionEvidence(token: first.currentToken, request: composed,
                                               compilation: first.execution.compilation))
    }
    var card = try JSONSerialization.jsonObject(with: control.card) as! [String: Any]; card["catalogSHA256"] = String(repeating: "0", count: 64)
    #expect(throws: CatalogError.self) { try report.validate(library: library, nativeCardData: control.bytes(card)) }
}

@Test func releasedReviewLibraryLoadsExactAdmittedResourcesWithoutChangingBaseline() throws {
    let library = try FixtureLibrary.loadReview()
    #expect(library.identity.catalogVersion == "review-2026-10-24.1")
    #expect(library.identity.catalogSHA256 == "f3dd2660f23204787d6010ae128faa59893e3c1c13dd2345a73cbec1cc7f544b")
    #expect(library.snapshot.fixtures.count == 168 && library.outline.collections.count == 4 && library.groups.count == 39)
    #expect(try FixtureCatalog.load().fixtureCount == 136)
    #expect(try FixtureCatalogAdmission.current().catalogSHA256 == library.identity.baselineCatalogSHA256)
}
