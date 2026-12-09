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

    func testActualRawAndCommonOwnersRetainExactPhysicalInventoryWithSeparateProducers() throws {
        let raw = try owner(.w23RawDataLiteral(),context:.w23RawDataLiteral)
        let common = try owner(.w23CommonSource(),context:.w23CommonSource)
        defer { try? raw.close(); try? common.close() }
        XCTAssertEqual(raw.closure,common.closure)
        XCTAssertEqual(raw.metrics.faces,common.metrics.faces)
        for face in raw.metrics.faces { XCTAssertEqual(raw.metrics.preparationScalars(face:face),common.metrics.preparationScalars(face:face)) }
        XCTAssertEqual(raw.metrics.producerRevision,KaTeXMetrics.w23RawDataRevision)
        XCTAssertEqual(raw.producerRevision,KaTeXFontProvider.w23RawDataRevision)
        XCTAssertNotEqual(raw.producerRevision,common.producerRevision)
    }

    func testActualOneBodyRowsAreTransparentAcrossBinarySpacingAndStructuredBodies() throws {
        let registry = try RegistrySnapshot.w23RawDataLiteral(), controlRegistry = try RegistrySnapshot.w23CommonSource()
        let raw = try owner(registry,context:.w23RawDataLiteral), control = try owner(controlRegistry,context:.w23CommonSource)
        defer { try? raw.close(); try? control.close() }
        let cases = [
            ("\\htmlData{key=value}{x+}y","x+y"),
            ("x\\htmlData{key=value}{+y}","x+y"),
            ("\\htmlData{key=value}{x}\\htmlData{key=two}{+}y","x+y"),
            ("x+\\htmlData{key=value}{}","x+"),
            ("\\htmlData{key=value}{\\sqrt[3]{\\frac{x}{y}}}","\\sqrt[3]{\\frac{x}{y}}"),
            ("\\htmlData{a=one,a=two}{\\scriptstyle x_i}","\\scriptstyle x_i"),
            ("\\htmlData{key=<b>}{\\sum_i^n x}","\\sum_i^n x")
        ]
        struct Pair: Encodable {
            let kind = "Actual B raw/control source and C native layout; metadata inert; Core/draw/comparison/timing notRun"
            let testedSource: String
            let raw, control: LayoutResult
        }
        for mode in [MathMode.inline,.display] { for (i,pair) in cases.enumerated() {
            let key = "C22.raw.literal.\(mode.rawValue).\(i)"
            let doc = try compile(pair.0,registry:registry,mode:mode,key:key+".raw")
            let plain = try compile(pair.1,registry:controlRegistry,mode:mode,key:key+".control")
            XCTAssertEqual(doc.draft.producer,.compatibilityCompiler(revision:RawDataContract.compilerProducer))
            let wrappers = doc.draft.nodes.filter { $0.rawDataAnnotation != nil }
            XCTAssertFalse(wrappers.isEmpty)
            for wrapper in wrappers {
                XCTAssertEqual(wrapper.origin.recipeID,RawDataContract.wrapperRecipeID)
                guard case .row(let children) = wrapper.kind else { return XCTFail("Original raw body was regrouped") }
                XCTAssertEqual(children.count,1)
                XCTAssertTrue(doc.draft.nodes.contains { children.contains($0.id) })
            }
            let a = try layout(doc,owner:raw), b = try layout(plain,owner:control)
            XCTAssertEqual(a.displayList.metrics,b.displayList.metrics)
            XCTAssertEqual(geometry(a.displayList.operations),geometry(b.displayList.operations))
            XCTAssertEqual(a.displayList.producer,.layoutEngine(revision:KaTeXLayout.w23RawDataRevision))
            try save(Pair(testedSource:ProcessInfo.processInfo.environment["RHOE_C22_TESTED_SOURCE"] ?? "notSupplied",raw:a,control:b),key:key+".native-pair")
        } }
    }

    func testActualRawMetadataAndSourceCannotCrossCommonOrPilotContextGuards() throws {
        let rawRegistry = try RegistrySnapshot.w23RawDataLiteral(), commonRegistry = try RegistrySnapshot.w23CommonSource()
        let raw = try owner(rawRegistry,context:.w23RawDataLiteral), common = try owner(commonRegistry,context:.w23CommonSource)
        defer { try? raw.close(); try? common.close() }
        let annotated = try compile("\\htmlData{key=value}{x}",registry:rawRegistry,mode:.inline,key:"C22.raw.reject.annotated")
        let ordinary = try compile("x",registry:commonRegistry,mode:.inline,key:"C22.raw.reject.common")
        for (doc,target) in [(annotated,common),(ordinary,raw)] {
            let request = try LayoutRequest(notation:doc,profile:target.context.layoutProfile,nominalSize:DrawingPoints(20),resources:target.closure)
            guard case .unsupported(let diagnostics) = try KaTeXLayout(metrics:target.metrics).layout(request) else {
                return XCTFail("Raw/common context mismatch was admitted")
            }
            XCTAssertTrue(diagnostics.contains { $0.code == .resourceMismatch })
        }
    }
}
