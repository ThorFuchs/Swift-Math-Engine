#if os(macOS)
import Foundation
import Dispatch
import Darwin
import CryptoKit
import Synchronization
import CoreGraphics
import XCTest
import SwiftMathNative
import SwiftMathModel

private final class SharedWorkerResult: Sendable {
    let value = Mutex<Result<String, any Error>?>(nil)
}

/// Each invocation runs in a separate supervised test process. CASE_START is
/// flushed before calling the real public engine on the requested worker stack.
final class SharedExecutionWorkerTests: XCTestCase {
    func testCrashIsolatedSharedExecution() throws {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["RHOE_SHARED_WORKER_DIR"], let name = env["RHOE_SHARED_WORKER_CASE"],
              let mode = env["RHOE_SHARED_WORKER_STACK"], let sourceSHA = env["RHOE_SHARED_WORKER_SOURCE"],
              let binarySHA = env["RHOE_SHARED_WORKER_BINARY"] else {
            throw XCTSkip("Explicit crash-isolated shared worker only")
        }
        guard ["underbrace", "text", "recursive", "operator-v2", "fence-v2", "matrix-v2", "accent-v2",
               "limit-v3", "delimiter-v3", "matrix-v3", "accent-v3", "mixed-v3", "grouped-v4", "text-v9", "text-v10", "text-v11", "text-v12", "relation-v15"].contains(name), ["small", "natural"].contains(mode),
              sourceSHA.utf8.count == 40, binarySHA.utf8.count == 64 else {
            throw ContractError.invalid("Invalid shared worker parameters")
        }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let box = SharedWorkerResult(), finished = DispatchSemaphore(value: 0)
        let thread = Thread {
            defer { finished.signal() }
            do {
                let stack = Int(pthread_get_stacksize_np(pthread_self()))
                guard let binary = Bundle(for: SharedExecutionWorkerTests.self).executableURL else {
                    throw ContractError.invalid("Missing loaded worker binary")
                }
                let actualBinary = Self.digest(try Data(contentsOf: binary))
                guard actualBinary == binarySHA else { throw ContractError.invalid("Loaded worker binary mismatch") }
                var threadID: UInt64 = 0
                guard pthread_threadid_np(nil, &threadID) == 0 else { throw ContractError.invalid("Missing worker thread ID") }
                let identity: [String: Any] = ["case": name, "stackMode": mode, "sourceSHA": sourceSHA,
                    "binarySHA256": actualBinary, "binaryPath": binary.path, "pid": Int(getpid()),
                    "threadID": threadID, "isMainThread": Thread.isMainThread, "actualStackBytes": stack,
                    "requestedStackBytes": mode == "small" ? (524_288 as Any) : (NSNull() as Any)]
                try Self.journal(directory, event: "CASE_START", fields: identity)
                guard !Thread.isMainThread, mode != "small" || (stack >= 524_288 && stack <= 544 * 1024) else {
                    throw ContractError.invalid("Shared worker stack is outside the selected model")
                }
                let engine = HeadlessEngine()
                var semantic: [String: String] = [:], pdfs: [String: String] = [:]
                if name == "recursive" {
                    do {
                        _ = try engine.executeShared(.init(source: #"\def\f{\f}\f"#, documentID: "shared-worker", revision: 1,
                            input: .sharedV1, output: .presentationMathML, budgets: .init(expansionSteps: 3)))
                        throw ContractError.invalid("Recursive expansion unexpectedly completed")
                    } catch let failure as HeadlessFailure {
                        guard failure.stage == .source && failure.diagnostics.contains(where: { $0.code == .resourceExhausted }) else { throw failure }
                    }
                    let recovered = try engine.executeShared(.init(source: "x", documentID: "shared-worker", revision: 2,
                        input: .sharedV1, output: .presentationMathML))
                    semantic["recoveryInspection"] = Self.digest(try InspectionEncoding.encode(recovered.compilation.inspection))
                    semantic["recoveryMathML"] = Self.digest(recovered.result.data)
                } else {
                    let sources = ["underbrace": #"\underbrace{x_1+\cdots+x_n}_{S}"#,
                        "text": #"\overbrace{a+\cdots+a}^{n\text{ terms}}"#,
                        "operator-v2": #"\sum_{i=1}^{n}i"#, "fence-v2": #"\left(x+y\right)"#,
                        "matrix-v2": #"\begin{matrix}a&b\\c&d\end{matrix}"#, "accent-v2": #"\hat{x}"#,
                        "limit-v3": #"\sum\limits_{i}^{n}i"#, "delimiter-v3": #"\bigl(x\bigr)"#,
                        "matrix-v3": #"\begin{array}{lr}a&b\\c&d\end{array}"#, "accent-v3": #"\widehat{abc}"#,
                        "mixed-v3": #"\left(x+\text{hi}\right)"#,
                        "grouped-v4": #"\def\d{(}\big{\d}"#,
                        "text-v9": #"\def\v{ñâô}\textbf{\textit{\v}}"#,
                        "text-v10": #"\def\v{ÍĆŹ}\textbf{\textit{\v}}"#,
                        "text-v11": #"\def\v{íĵıȷ}\textit{\v}"#,
                        "text-v12": #"\def\v{ÅçŮşģ}\textbf{\textit{\v}}"#,
                        "relation-v15": #"\def\f{\neq}x\f y"#]
                    guard let source = sources[name] else { throw ContractError.invalid("Missing worker source") }
                    let selection: HeadlessInput = name.hasSuffix("-v15") ? .sharedV15 : name.hasSuffix("-v12") ? .sharedV12 : name.hasSuffix("-v11") ? .sharedV11 : name.hasSuffix("-v10") ? .sharedV10 : name.hasSuffix("-v9") ? .sharedV9 : name.hasSuffix("-v4") ? .sharedV4 : name.hasSuffix("-v3") ? .sharedV3 : name.hasSuffix("-v2") ? .sharedV2 : .sharedV1
                    if name == "relation-v15" {
                        do {
                            _ = try engine.executeShared(.init(source: source, documentID: "shared-worker", revision: 0,
                                input: selection, output: .presentationMathML, budgets: .init(expansionSteps: 1)))
                            throw ContractError.invalid("Generated relation budget unexpectedly succeeded")
                        } catch let failure as HeadlessFailure {
                            guard failure.stage == .source && failure.diagnostics.contains(where: { $0.code == .resourceExhausted }) else { throw failure }
                        }
                    }
                    for (label, backend) in [("katex", HeadlessBackend.kaTeXFonts), ("opentype", .openType)] {
                        let value = try engine.executeShared(.init(source: source, documentID: "shared-worker", revision: 1,
                            input: selection, mode: .display, output: .pdf(backend)))
                        guard let layout = value.result.nativeLayout, let pdf = value.result.nativePDF,
                              let provider = CGDataProvider(data: pdf.data as CFData),
                              let document = CGPDFDocument(provider), document.numberOfPages == 1 else {
                            throw ContractError.invalid("Shared worker did not create an actual PDF")
                        }
                        let mathML = try engine.exportSharedPresentation(value)
                        if name == "relation-v15" {
                            guard String(decoding: mathML.data, as: UTF8.self).contains("≠"),
                                  let node = value.compilation.inspection.draft.nodes.first(where: { $0.negatedRelationIntent != nil }),
                                  let provenance = node.origin.expansions.first?.generatedRelation,
                                  provenance.contributors == node.origin.spans,
                                  value.compilation.inspection.trace.generated.contains(where: {
                                      $0.id == provenance.tokenID && $0.eventIndex == provenance.eventIndex
                                  }) else {
                                throw ContractError.invalid("Generated relation semantics or provenance missing")
                            }
                        }
                        semantic[label + "Inspection"] = Self.digest(try InspectionEncoding.encode(value.compilation.inspection))
                        semantic[label + "DisplayList"] = Self.digest(try InspectionEncoding.encode(layout.displayList))
                        semantic[label + "MathML"] = Self.digest(mathML.data)
                        pdfs[label] = Self.digest(pdf.data)
                    }
                }
                let normalized = try JSONSerialization.data(withJSONObject: semantic, options: [.sortedKeys])
                try normalized.write(to: directory.appendingPathComponent("semantic.json"), options: .atomic)
                var end = identity; end["semanticSHA256"] = Self.digest(normalized); end["pdfSHA256"] = pdfs
                try Self.journal(directory, event: "CASE_END", fields: end)
                box.value.withLock { $0 = .success(Self.digest(normalized)) }
            } catch { box.value.withLock { $0 = .failure(error) } }
        }
        thread.name = "SwiftMathEngine shared public worker " + name
        if mode == "small" { thread.stackSize = 524_288 }
        thread.start()
        guard finished.wait(timeout: .now() + 90) == .success else { throw ContractError.invalid("Shared worker timed out") }
        _ = try XCTUnwrap(box.value.withLock { $0 }).get()
    }
    private static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    private static func journal(_ directory: URL, event: String, fields: [String: Any]) throws {
        var record = fields; record["event"] = event
        let bytes = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]) + Data([10])
        let url = directory.appendingPathComponent("journal.jsonl")
        if !FileManager.default.fileExists(atPath: url.path) {
            guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw ContractError.invalid("Cannot create shared worker journal") }
        }
        let handle = try FileHandle(forWritingTo: url); defer { try? handle.close() }
        try handle.seekToEnd(); try handle.write(contentsOf: bytes); try handle.synchronize()
    }
}
#endif
