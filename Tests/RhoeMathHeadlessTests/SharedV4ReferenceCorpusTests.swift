#if os(macOS)
import Foundation
import CryptoKit
import CoreGraphics
import XCTest
import RhoeMathHeadless
import RhoeMathModel

/// Finite cross-stage corpus. It records real execution; acceptance is not a
/// semantic, pixel or browser comparison. An ordinary package run skips it.
final class SharedV4ReferenceCorpusTests: XCTestCase {
    private struct Reference: Decodable {
        struct Case: Decodable { let id, source, reference: String }
        let schema, katex, distributionSHA256: String
        let cases: [Case]
    }
    func testCurrentSharedV4Corpus() throws {
        let env = ProcessInfo.processInfo.environment
        guard let directory = env["RHOE_V4_CORPUS_DIR"],
              let referencePath = env["RHOE_V4_CORPUS_REFERENCE"],
              let sourceSHA = env["RHOE_V4_CORPUS_SOURCE"] else {
            throw XCTSkip("Explicit supervised v4 corpus only")
        }
        XCTAssertEqual(sourceSHA.utf8.count, 40)
        let referenceBytes = try Data(contentsOf: URL(fileURLWithPath: referencePath))
        let reference = try JSONDecoder().decode(Reference.self, from: referenceBytes)
        XCTAssertEqual(reference.schema, "RC1.SharedV4.ReferenceCorpus.v1")
        XCTAssertEqual(reference.katex, "0.19.1")
        XCTAssertEqual(reference.distributionSHA256, "8f4f4efac9e80863b0ef9946c004928ad3bd33bbbeabcc8531c605c82a1bb545")
        XCTAssertEqual(reference.cases.count, 18)
        XCTAssertEqual(Set(reference.cases.map(\.id)).count, reference.cases.count)
        let root = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let engine = HeadlessEngine()
        let expectedSourceGaps: Set<String> = ["generated-text-leaf", "generated-text-command", "styled-text", "unicode-text"]
        var rows: [[String: Any]] = []
        for item in reference.cases {
            var row: [String: Any] = ["id": item.id, "source": item.source, "mode": "inline",
                "reference": item.reference, "comparison": "notRun"]
            if item.reference == "rejected" {
                do {
                    _ = try engine.executeShared(.init(source: item.source, input: .sharedV4, output: .presentationMathML))
                    row["sourceStage"] = "unexpectedAcceptance"
                    XCTFail("Reference rejection accepted: \(item.id)")
                } catch let failure as HeadlessFailure {
                    row["sourceStage"] = failure.stage.rawValue
                    row["diagnostics"] = failure.diagnostics.map { $0.message }
                    XCTAssertEqual(failure.stage, .source, item.id)
                }
                row["native"] = "notRun"; row["mathML"] = "notRun"
                rows.append(row); continue
            }
            var outputs: [String: Any] = [:]
            for (label, backend) in [("katex", HeadlessBackend.kaTeXFonts), ("openType", .openType)] {
                do {
                    let result = try engine.executeShared(.init(source: item.source, documentID: "corpus-" + item.id,
                        input: .sharedV4, mode: .inline, output: .pdf(backend)))
                    if expectedSourceGaps.contains(item.id) { XCTFail("Previously rejected source now compiles: review \(item.id)") }
                    let pdf = result.result.data
                    guard let layout = result.result.nativeLayout,
                          let provider = CGDataProvider(data: pdf as CFData), let doc = CGPDFDocument(provider), doc.numberOfPages == 1 else {
                        throw ContractError.invalid("Corpus output has no single-page native PDF")
                    }
                    let inspection = try InspectionEncoding.encode(result.compilation.inspection)
                    let display = try InspectionEncoding.encode(layout.displayList)
                    let resources = try InspectionEncoding.encode(result.result.fontResources)
                    let prefix = item.id + "-" + label
                    for (suffix, data) in [(".pdf", pdf), (".inspection.json", inspection),
                                           (".display.json", display), (".resources.json", resources)] {
                        try data.write(to: root.appendingPathComponent(prefix + suffix), options: .withoutOverwriting)
                    }
                    var stages: [String: Any] = ["sourceStage":"compiled", "native":"drawn", "pdfPages":doc.numberOfPages,
                        "pdfSHA256":Self.sha(pdf),
                        "inspectionSHA256":Self.sha(inspection), "displayListSHA256":Self.sha(display),
                        "resourcesSHA256":Self.sha(resources), "layoutProfile":result.result.layoutProfile?.rawValue ?? "missing",
                        "compilerProducer":result.result.compilerProducer, "rendererRevision":result.result.rendererRevision ?? "missing"]
                    do {
                        let mathML = try engine.exportSharedPresentation(result)
                        try mathML.data.write(to: root.appendingPathComponent(prefix + ".mathml"), options: .withoutOverwriting)
                        stages["mathML"] = "exported"; stages["mathMLSHA256"] = Self.sha(mathML.data)
                    } catch {
                        stages["mathML"] = "failed"; stages["mathMLError"] = String(describing: error)
                        XCTFail("\(item.id) \(label) MathML failed after native drawing: \(error)")
                    }
                    outputs[label] = stages
                    if item.id == "arrow" && label == "openType" { XCTFail("Previously refused arrow now draws; review its construction") }
                } catch let failure as HeadlessFailure {
                    outputs[label] = ["sourceStage": failure.stage == .request ? "notRun" : failure.stage == .source ? "failed" : "compiled",
                        "native":"notDrawn", "failedStage":failure.stage.rawValue, "message":failure.message,
                        "diagnostics":failure.diagnostics.map { $0.message }, "mathML":"notRun"]
                    if expectedSourceGaps.contains(item.id) {
                        XCTAssertEqual(failure.stage, .source, item.id)
                    } else if item.id == "arrow" && label == "openType" {
                        XCTAssertEqual(failure.stage, .layout)
                        XCTAssertTrue(failure.diagnostics.contains { $0.message.contains("active joint below minimum overlap") })
                    } else { XCTFail("\(item.id) \(label): \(failure)") }
                }
            }
            row["outputs"] = outputs; rows.append(row)
        }
        XCTAssertEqual(rows.count, reference.cases.count)
        let output: [String: Any] = ["schema":"RC1.SharedV4.StageCorpus.v1", "source":sourceSHA,
            "referenceSHA256":Self.sha(referenceBytes), "referenceVersion":reference.katex,
            "referenceDistributionSHA256":reference.distributionSHA256,
            "scope":"Finite actual execution; reference acceptance is not semantic or visual equivalence", "cases":rows]
        let data = try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: root.appendingPathComponent("STAGES.json"), options: .withoutOverwriting)
    }
    private static func sha(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
}
#endif
