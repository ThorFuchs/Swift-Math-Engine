import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML
@testable import SwiftMathFixtureKit

final class W24CurrentContractTests:XCTestCase {
    func testEverydayDisplayEnvironmentConservesOriginalProvenanceAndTupleGuards() throws {
        // Exact current530 roadmap-02.display witness. Source admission is
        // independent of the existing unsupported native display layout.
        let text = #"\begin{align*}a&=b\\[1pt]c&=d\end{align*}"#
        let current = try RegistrySnapshot.w24EverydaySource()
        func compiled(_ registry: RegistrySnapshot) throws -> ValidatedNotationDocument {
            let request = try CompileRequest(sources: .init(primary: .init(
                key: .init(documentID: "E24.display-conservation", revision: 1),
                text: text, profile: W24Contract.sourceProfile)), registry: registry.identity, mode: .display)
            let outcome = try TeXCompiler(registry: registry).compile(request)
            guard case .compiled(let document) = outcome else {
                throw ContractError.invalid("Exact existing display environment must compile: "
                    + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
            }
            return document
        }
        let document = try compiled(current), legacy = try compiled(.w23CommonSource())
        XCTAssertEqual(document.schemaVersion, 9)
        XCTAssertEqual(legacy.schemaVersion, 8)
        XCTAssertEqual(document.draft.sources.primary.text, text)
        let table = try XCTUnwrap(document.draft.nodes.first {
            if case .table(_, let intent) = $0.kind { return intent.environment.isDisplayEnvironment }
            return false
        })
        guard case .table(_, let intent) = table.kind else { return XCTFail("Missing real display table") }
        let provenance = try XCTUnwrap(intent.displayProvenance)
        XCTAssertEqual(try document.draft.sources.primary.slice(provenance.beginName), "{align*}")
        XCTAssertEqual(try document.draft.sources.primary.slice(provenance.endName), "{align*}")
        XCTAssertTrue(intent.ignoredDisplayBreaks.isEmpty)
        let distances = try XCTUnwrap(intent.authoring).rowDistances
        XCTAssertEqual(distances.count, 1)
        let distance = try XCTUnwrap(distances.first)
        XCTAssertEqual(distance.row, 0)
        XCTAssertEqual(distance.length.value, 1)
        XCTAssertEqual(distance.length.unit, .pt)
        let distanceSpan = try XCTUnwrap(distance.origin.spans.first)
        XCTAssertEqual(try document.draft.sources.primary.slice(distanceSpan), #"\\[1pt]"#)
        let bytes = try InspectionEncoding.encode(document)
        XCTAssertEqual(try InspectionEncoding.encode(JSONDecoder().decode(ValidatedNotationDocument.self, from: bytes)), bytes)
        let original = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        func refuse(_ mutate: (inout [String: Any]) throws -> Void) throws {
            var root = original, draft = try XCTUnwrap(root["draft"] as? [String: Any])
            try mutate(&draft); root["draft"] = draft
            XCTAssertThrowsError(try JSONDecoder().decode(ValidatedNotationDocument.self,
                from: JSONSerialization.data(withJSONObject: root)))
        }
        try refuse { $0["producer"] = ["compatibilityCompiler": ["revision": W23Contract.compilerProducer]] }
        try refuse { $0["registry"] = try JSONSerialization.jsonObject(with: InspectionEncoding.encode(W23Contract.sourceRegistry)) }
        try refuse { $0["mode"] = "inline" }
        try refuse { draft in
            var nodes = try XCTUnwrap(draft["nodes"] as? [[String: Any]])
            let i = try XCTUnwrap(nodes.firstIndex {
                ($0["kind"] as? [String: Any])?["table"] != nil
            })
            var kind = try XCTUnwrap(nodes[i]["kind"] as? [String: Any])
            var payload = try XCTUnwrap(kind["table"] as? [String: Any])
            var value = try XCTUnwrap(payload["intent"] as? [String: Any])
            var proof = try XCTUnwrap(value["displayProvenance"] as? [String: Any])
            var span = try XCTUnwrap(proof["beginName"] as? [String: Any])
            span["end"] = span["start"]; proof["beginName"] = span
            value["displayProvenance"] = proof; payload["intent"] = value
            kind["table"] = payload; nodes[i]["kind"] = kind; draft["nodes"] = nodes
        }
    }
    func testPreEncodingBudgetVisitsNestedStringsAndCountsBase64WithoutExpansion() throws {
        struct Fields:Encodable { let messages:[String];let bytes:Data;let enabled:Bool;let index:Int;let number:Double }
        let value=Fields(messages:["é","e\u{301}","\"\n\\"],bytes:Data(repeating:1,count:65_536),enabled:true,index:Int.max,number:0.000001)
        let data=try InspectionEncoding.encode(value)
        XCTAssertNoThrow(try ReportEncodingBudget.validate(value,limit:data.count))
        XCTAssertThrowsError(try ReportEncodingBudget.validate(value,limit:64))
        XCTAssertNoThrow(try ReportEncodingBudget.validate(Data([0,1]),limit:6))
        XCTAssertThrowsError(try ReportEncodingBudget.validate(Data([0,1]),limit:5))
        XCTAssertThrowsError(try ReportEncodingBudget.validate([String(repeating:"x",count:1024)],limit:64))
    }
    func testCanonicallyEqualDiagnosticsHaveDistinctAuthorityBytes() throws {
        let a=Diagnostic(code:.invalidSyntax,severity:.error,backend:.source,sourceProfile:.katex0191,message:"é")
        let b=Diagnostic(code:.invalidSyntax,severity:.error,backend:.source,sourceProfile:.katex0191,message:"e\u{301}")
        XCTAssertEqual(a,b)
        XCTAssertNotEqual(try InspectionEncoding.encode(a),try InspectionEncoding.encode(b))
    }
    func testActualEverydayDocumentRoundtripAndForgedOriginRefusal() throws {
        let registry=try RegistrySnapshot.w24EverydaySource()
        let request=try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"E24.decode",revision:1),
            text:"\\neq + \\notin + 𝛼",profile:W24Contract.sourceProfile)),registry:registry.identity,mode:.display)
        guard case .compiled(let document)=try TeXCompiler(registry:registry).compile(request) else {
            return XCTFail("Required actual everyday source did not compile")
        }
        XCTAssertEqual(document.schemaVersion,9)
        let bytes=try InspectionEncoding.encode(document)
        XCTAssertEqual(try InspectionEncoding.encode(JSONDecoder().decode(ValidatedNotationDocument.self,from:bytes)),bytes)
        var object=try XCTUnwrap(JSONSerialization.jsonObject(with:bytes) as? [String:Any])
        object["schemaVersion"]=8
        XCTAssertThrowsError(try JSONDecoder().decode(ValidatedNotationDocument.self,from:JSONSerialization.data(withJSONObject:object)))
        object=try XCTUnwrap(JSONSerialization.jsonObject(with:bytes) as? [String:Any])
        var draft=try XCTUnwrap(object["draft"] as? [String:Any])
        var nodes=try XCTUnwrap(draft["nodes"] as? [[String:Any]])
        let index=try XCTUnwrap(nodes.firstIndex{$0["negatedRelationIntent"] != nil})
        var origin=try XCTUnwrap(nodes[index]["origin"] as? [String:Any])
        var expansions=try XCTUnwrap(origin["expansions"] as? [[String:Any]])
        expansions.append(try XCTUnwrap(expansions.first));origin["expansions"]=expansions
        nodes[index]["origin"]=origin;draft["nodes"]=nodes;object["draft"]=draft
        XCTAssertThrowsError(try JSONDecoder().decode(ValidatedNotationDocument.self,from:JSONSerialization.data(withJSONObject:object)))
    }
    func testActualEverydayPresentationBindsCurrentPolicyAndOldProfileRefusesNewRegistry() throws {
        let registry=try RegistrySnapshot.w24EverydaySource()
        let request=try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"E24.publication",revision:1),
            text:"\\boldsymbol{\\sin} x + \\neq",profile:W24Contract.sourceProfile)),registry:registry.identity,mode:.display)
        func key(_ profile:LayoutProfile) throws -> W23ReferenceRequestIdentity {
            try .init(referenceContext:.current(),request:request,token:.init(id:"E24.current",generation:1),
                instanceID:"E24.instance",fixtureID:"w23-canonical-a22-f01",sourceEpoch:1,nativeProfile:profile,fontSizeCSSPixels:20,dark:false)
        }
        XCTAssertThrowsError(try key(.openTypeW23))
        let identity=try key(.openTypeW24)
        guard case .compiled(let document)=try TeXCompiler(registry:registry).compile(request) else {
            return XCTFail("Required actual everyday source did not compile")
        }
        let outcome=try CoreExporter(registry:registry,middleSpacing:.classlessMiddle).export(document,target:.presentationW23)
        let publication=try W23PresentationPublication(identity:identity,compilation:document,target:.presentationW23,outcome:outcome)
        guard case .exported(let bundle)=publication.outcome else { return XCTFail("Required actual Presentation export unavailable") }
        XCTAssertEqual(bundle.stylesheetRevision,W23PresentationPublication.everydayPolicyRevision)
        XCTAssertEqual(NativeEvidenceDigest.bytes(Data(bundle.css.utf8)),W23PresentationPublication.everydayCSSDigest)
        XCTAssertTrue(bundle.markup.contains("𝐬𝐢𝐧"))
        _ = try JSONDecoder().decode(W23PresentationPublication.self,from:InspectionEncoding.encode(publication))
    }
    func testCanonical235PreservesAllParentObjectsAndGroups() throws {
        let parent=try FixtureLibrary.loadE21FractionProfiles(), current=try FixtureLibrary.loadW24Canonical()
        XCTAssertEqual(parent.snapshot.fixtures.count,227)
        XCTAssertEqual(current.snapshot.fixtures.count,235)
        let e=JSONEncoder();e.outputFormatting=[.sortedKeys]
        let rows=Dictionary(uniqueKeysWithValues:current.snapshot.fixtures.map{($0.id,$0)})
        let groups=Dictionary(uniqueKeysWithValues:current.groups.map{($0.id,$0)})
        for old in parent.snapshot.fixtures { XCTAssertEqual(try e.encode(old),try e.encode(XCTUnwrap(rows[old.id]))) }
        for old in parent.groups { XCTAssertEqual(try e.encode(old),try e.encode(XCTUnwrap(groups[old.id]))) }
        XCTAssertEqual(current.admission.nativeCards,parent.admission.nativeCards)
        XCTAssertEqual(current.identity.parent,FixtureLibraryParent(parent.identity))
    }
    func testSidecarKeepsUnknownDistinctFromIntentAndRejectsTamperedDecode() throws {
        let sidecar=try W24FixtureReferenceIntent.load()
        XCTAssertEqual(sidecar.entries.count,235)
        XCTAssertEqual(sidecar.entries.filter{$0.expected==nil}.count,227)
        XCTAssertEqual(sidecar.entries.filter{$0.expected=="accept"}.count,8)
        let bytes=try JSONEncoder().encode(sidecar)
        _ = try JSONDecoder().decode(W24FixtureReferenceIntent.self,from:bytes)
        var object=try XCTUnwrap(JSONSerialization.jsonObject(with:bytes) as? [String:Any])
        var entries=try XCTUnwrap(object["entries"] as? [[String:Any]])
        entries[0]["expected"]="accept";object["entries"]=entries
        XCTAssertThrowsError(try JSONDecoder().decode(W24FixtureReferenceIntent.self,from:JSONSerialization.data(withJSONObject:object)))
    }
    func testEditedOrForeignRequestsDoNotInheritAnExpectation() throws {
        let sidecar=try W24FixtureReferenceIntent.load()
        let row=try XCTUnwrap(sidecar.entries.first{$0.expected != nil})
        func request(_ text:String,_ registry:RegistryIdentity) throws -> CompileRequest {
            try .init(sources:.init(primary:.init(key:.init(documentID:"E24.intent",revision:1),text:text,
                profile:W24Contract.sourceProfile)),registry:registry,mode:row.displayMode ? .display:.inline)
        }
        XCTAssertEqual(sidecar.entry(fixtureID:row.fixtureID,request:try request(row.source,W24Contract.sourceRegistry))?.expected,"accept")
        XCTAssertNil(sidecar.entry(fixtureID:row.fixtureID,request:try request(row.source+"x",W24Contract.sourceRegistry)))
        XCTAssertNil(sidecar.entry(fixtureID:row.fixtureID,request:try request(row.source,W23Contract.sourceRegistry)))
    }
    func testTransportBoundariesRefuseOverflowAndOversizedFileBeforeDecode() throws {
        XCTAssertEqual(try W23CurrentReport.checkedByteCount([64,64],limit:128),128)
        XCTAssertEqual(try W23CurrentReport.checkedByteCount([Int.max-1,1],limit:Int.max),Int.max)
        XCTAssertThrowsError(try W23CurrentReport.checkedByteCount([Int.max,1],limit:Int.max))
        XCTAssertThrowsError(try W23CurrentReport.checkedByteCount([-1],limit:128))
        XCTAssertThrowsError(try W23CurrentReport.checkedByteCount([129],limit:128))
        XCTAssertThrowsError(try W23CurrentReport.decode(Data("{}".utf8)))
    }
}
