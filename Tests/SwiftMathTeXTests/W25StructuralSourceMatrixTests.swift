import Foundation
#if os(Linux)
import Crypto
#else
import CryptoKit
#endif
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation
import SwiftMathTeX

/// An explicitly requested record-only source/projection experiment. This is
/// not a second fixture catalogue, source conformance oracle or native result.
final class W25StructuralSourceMatrixTests: XCTestCase {
    func testRecordExactAuthoringSeedsThroughPublicSourceAndProjection() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let input = environment["RHOE_B25_SEEDS"], let root = environment["RHOE_B25_EVIDENCE_ROOT"] else {
            throw XCTSkip("E supplies exact W25 seeds and a fresh owned evidence root for this record-only matrix")
        }
        let inputData = try Data(contentsOf: URL(fileURLWithPath: input))
        guard inputData.count <= 262_144,
              Self.digest(inputData) == "be5d4292302fdbf255ddbc7501d56eb1bb641ed14482f15fe088df4da674a32c",
              let envelope = try JSONSerialization.jsonObject(with: inputData) as? [String: Any],
              envelope["kind"] as? String == "W25.StructuralAuthoringSeeds.v1",
              envelope["admittedFixtures"] as? Bool == false,
              envelope["outcomesPrefilled"] as? Bool == false,
              let cases = envelope["cases"] as? [[String: Any]], cases.count == 78 else {
            throw ContractError.invalid("Changed or foreign W25 research seeds")
        }
        let output = URL(fileURLWithPath: root, isDirectory: true)
            .appendingPathComponent("B25-source-matrix-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let compiler = TeXCompiler(registry: try .w24EverydaySource())
        let control = try b25Request("x+1", id: "B25.matrix.recovery")
        let controlOutcome = try compiler.compile(control)
        guard case .compiled = controlOutcome else { return XCTFail("Missing actual same-compiler recovery control") }
        let baseline = try InspectionEncoding.encode(controlOutcome)
        var rows = cases.map { ["id": $0["id"] ?? "invalid", "compile": "notRun", "projection": "notRun",
                               "Core": "notRun", "native": "notRun", "comparison": "notRun"] as [String: Any] }
        var primaryCalls = 0, primaryReturns = 0, recoveryCalls = 1, artifactBytes = 0
        func artifact(_ name: String, _ bytes: Data) throws {
            guard bytes.count <= 32 * 1_048_576 - artifactBytes else {
                throw ContractError.invalid("Structural matrix exceeds32MiB raw evidence bound")
            }
            try bytes.write(to: output.appendingPathComponent(name), options: .withoutOverwriting)
            artifactBytes += bytes.count
        }
        try artifact("control.CompileOutcome.json", baseline)
        func persist() throws {
            let summary: [String: Any] = ["kind":"B.W25.StructuralSourceProjectionRecord.v1",
                "recordOnly":true,"admittedFixtures":false,"referenceAssertions":0,
                "inputSHA256":Self.digest(inputData),"sourceRegistry":W24Contract.registryRevision,
                "sourceRegistrySHA256":W24Contract.registryDigest,"sourceCompiler":W24Contract.compilerProducer,
                "projectionProfile":LayoutProfile.openTypeW25.rawValue,
                "projectionProducer":OpenTypeW25Contract.projectionProducer,
                "projectionMapSHA256":OpenTypeW25Contract.logicalMapSHA256,
                "primarySourceStarts":primaryCalls,"primaryReturnedOutcomes":primaryReturns,
                "separateRecoverySourceStarts":recoveryCalls,"retainedArtifactBytes":artifactBytes,
                "rawEvidenceBudgetBytes":32 * 1_048_576,
                "CoreCalls":0,"nativeCalls":0,"browserCalls":0,"rows":rows]
            let bytes = try JSONSerialization.data(withJSONObject: summary, options: [.sortedKeys, .prettyPrinted])
            guard bytes.count <= 1_048_576 else { throw ContractError.invalid("Matrix summary exceeds finite evidence bound") }
            try bytes.write(to: output.appendingPathComponent("STAGES.json"), options: .atomic)
        }
        try persist() // Remaining inputs stay explicitly notRun on an interruption.
        for (index, seed) in cases.enumerated() {
            guard let id = seed["id"] as? String, let text = seed["source"] as? String,
                  let modeText = seed["mode"] as? String, let mode = MathMode(rawValue: modeText),
                  let sourceSHA = seed["sourceUTF8SHA256"] as? String, Self.digest(Data(text.utf8)) == sourceSHA else {
                throw ContractError.invalid("Malformed finite seed")
            }
            rows[index]["sourceUTF8SHA256"] = sourceSHA
            rows[index]["mode"] = modeText
            let prefix = String(format: "%03d", index)
            let request = try b25Request(text, mode: mode, id: id)
            do {
                primaryCalls += 1; rows[index]["compile"] = "started"
                try persist()
                let outcome = try compiler.compile(request); primaryReturns += 1
                let wire = try InspectionEncoding.encode(outcome)
                try artifact(prefix + ".CompileOutcome.json", wire)
                rows[index]["compileOutcomeSHA256"] = Self.digest(wire)
                switch outcome {
                case .notRun:
                    rows[index]["compile"] = "notRun"
                case .rejected(let diagnostics):
                    rows[index]["compile"] = "rejected"
                    rows[index]["diagnosticCodes"] = diagnostics.map { $0.code.rawValue }
                case .compiled(let document):
                    rows[index]["compile"] = "compiled"
                    rows[index]["sourceBytesPreserved"] = document.draft.sources.primary.text.utf8.elementsEqual(text.utf8)
                    rows[index]["notationSchema"] = document.schemaVersion
                    rows[index]["logicalNodes"] = document.draft.nodes.count
                    rows[index]["decorations"] = document.draft.nodes.compactMap { $0.decorationIntent?.kind.rawValue }
                    rows[index]["fractions"] = document.draft.nodes.compactMap { $0.generalizedFractionIntent?.command.rawValue }
                    rows[index]["fences"] = document.draft.nodes.filter { $0.fenceIntent != nil }.count
                    rows[index]["tables"] = document.draft.nodes.compactMap { node -> String? in
                        if case .table(_, let intent) = node.kind { return intent.environment.rawValue }
                        return nil
                    }
                    do {
                        rows[index]["projection"] = "started"
                        let projection = try b25ConserveTreeAndProjection(document)
                        rows[index]["projection"] = "projected"
                        let bytes = try InspectionEncoding.encode(projection)
                        try artifact(prefix + ".Projection.json", bytes)
                        rows[index]["projectionSHA256"] = Self.digest(bytes)
                    } catch let failure as OpenTypeProjectionFailure {
                        rows[index]["projection"] = "refused"
                        rows[index]["projectionCode"] = failure.code.rawValue
                        rows[index]["projectionMessage"] = failure.message
                    }
                }
                recoveryCalls += 1
                let after = try InspectionEncoding.encode(compiler.compile(control))
                try artifact(prefix + ".RecoveryCompileOutcome.json", after)
                XCTAssertEqual(after, baseline, "Same compiler changed after seed " + id)
                rows[index]["sameCompilerRecoveryConserved"] = after == baseline
                try persist()
            } catch {
                if rows[index]["compile"] as? String == "started" { rows[index]["compile"] = "thrown" }
                rows[index]["thrownBoundary"] = String(describing: error)
                try persist()
                throw error // Constructor/unexpected throws are not unsupported results.
            }
        }
        XCTAssertEqual(primaryCalls, 78)
        print("B25_RECORD_ONLY_SOURCE_MATRIX=" + output.path)
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
