import Foundation
import Darwin
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Requires actual B literal/common compilers and E's acknowledged exact feature
/// gate. Metadata is inert. No caller-built notation or application of attributes.
final class W23RawDataLiteralContextTests: XCTestCase {
    private func owner(_ registry: RegistrySnapshot, context: KaTeXPreparationContext) throws -> KaTeXFontProvider {
        try .init(context:context,operatorSelection:registry.operatorDelimiterSelection(),
            tableSelection:registry.tableSelection(),authoringSelection:registry.authoringSelection(),
            featureSelection:registry.featureSelection())
    }
    private func save<T: Encodable>(_ value: T, key: String) throws {
        guard let path = ProcessInfo.processInfo.environment["RHOE_C22_RAW_LITERAL_DIR"] else { return }
        let directory = URL(fileURLWithPath:path,isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let file = directory.appendingPathComponent(key+".json")
        guard !FileManager.default.fileExists(atPath:file.path) else {
            throw ContractError.invalid("Preserve raw literal observations; use a fresh invocation directory")
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(value).write(to:file,options:.atomic)
    }
    private func compile(_ source: String, registry: RegistrySnapshot, mode: MathMode, key: String) throws -> ValidatedNotationDocument {
        let input = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:key,revision:1),text:source,
            profile:registry.manifest.sourceProfile)),registry:registry.identity,mode:mode)
        let output = try TeXCompiler(registry:registry).compile(input)
        try save(output,key:key+".compile")
        guard case .compiled(let doc) = output else { throw ContractError.invalid("Required real raw/control source did not compile") }
        XCTAssertEqual(doc.draft.sources,input.sources)
        XCTAssertEqual(doc.draft.registry,registry.identity)
        return doc
    }
    private func layout(_ doc: ValidatedNotationDocument, owner: KaTeXFontProvider) throws -> LayoutResult {
        let original = try InspectionEncoding.encode(doc), thread = pthread_self()
        let request = try LayoutRequest(notation:doc,profile:owner.context.layoutProfile,nominalSize:DrawingPoints(20),resources:owner.closure)
        guard case .prepared = try owner.prepare(.init(profile:request.profile,resources:request.resources)),
              case .laidOut(let result) = try KaTeXLayout(metrics:owner.metrics).layout(request) else {
            throw ContractError.invalid("Required real raw/control native preparation/layout unavailable")
        }
        XCTAssertEqual(try InspectionEncoding.encode(doc),original)
        XCTAssertNotEqual(pthread_equal(thread,pthread_self()),0)
        XCTAssertEqual(result.request,request)
        XCTAssertEqual(result.displayList.resources,owner.closure)
        XCTAssertEqual(Set(result.displayList.knownNodes),Set(doc.draft.nodes.map(\.id)))
        return result
    }
    private func geometry(_ operations: [DisplayOperation]) -> [DisplayOperation] {
        operations.map { operation in
            switch operation {
            case .glyphs(let run): .glyphs(.init(font:run.font,pointSize:run.pointSize,glyphs:run.glyphs,node:nil))
            case .fillRule(let rect,_): .fillRule(rect,node:nil)
            case .fillPath(let path,_): .fillPath(path,node:nil)
            default: operation
            }
        }
    }

    func testSeparateLiteralContextKeepsPhysicalAndFrozenPolicies() {
        let raw = KaTeXPreparationContext.w23RawDataLiteral
        XCTAssertEqual(raw.rawValue,"W23.C.katex-raw-data-literal.v1")
        XCTAssertEqual(raw.layoutProfile,.rhoeTeXW23RawDataLiteralV1)
        XCTAssertEqual(raw.sourceProfile,RawDataContract.sourceProfile)
        XCTAssertEqual(raw.notationSchemaVersion,FeatureContract.schemaVersion)
        XCTAssertTrue(raw.usesEmptyFractionPolicy)
        XCTAssertTrue(raw.usesCompatibilityRegistrationContract)
        XCTAssertTrue(raw.usesCompatibilityDisplayContract)
        XCTAssertEqual(raw.faces,KaTeXPreparationContext.w23CommonSource.faces)
        XCTAssertEqual(KaTeXPreparationContext.w23CommonSource.layoutProfile,.rhoeTeXW23)
        XCTAssertEqual(KaTeXPreparationContext.featuresEmptyFractions.layoutProfile,.rhoeTeXFeaturesV7)
    }



}
