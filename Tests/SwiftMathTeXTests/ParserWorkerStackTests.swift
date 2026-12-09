#if os(macOS)
import Foundation
import Dispatch
import Darwin
import CryptoKit
import Synchronization
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathContractFixtures

private struct ParserStackRun: Sendable {
    let actualStackBytes: Int
    let isMainThread: Bool
    let outcomes: [Data]
}

private final class ParserStackCell: Sendable {
    let value = Mutex<Result<ParserStackRun, any Error>?>(nil)
}

private enum ParserWorkerStack {
    static let boundedBytes = 512 * 1024
    static let crashRegionBytes = 544 * 1024
    static var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    /// A test-only worker, never a production compiler fallback/executor hop.
    /// Its requested stack is no larger than the actual Lab crash region.
    static func compile(_ requests: [CompileRequest], stackBytes: Int) throws -> ParserStackRun {
        let cell = ParserStackCell(), completion = DispatchSemaphore(value: 0)
        let worker = Thread {
            defer { completion.signal() }
            do {
                let size = Int(pthread_get_stacksize_np(pthread_self()))
                try progress(phase: "workerStarted", requested: stackBytes, observed: size)
                guard size >= stackBytes else {
                    throw ContractError.invalid("Requested parser worker stack was not provided")
                }
                let compiler = TeXCompiler(registry: try .featuresPrimaryDotless())
                var outcomes: [Data] = []
                for request in requests {
                    try progress(phase: "beforeCompile", requested: stackBytes, observed: size, request: request)
                    let actual = try compiler.compile(request)
                    let encoded = try InspectionEncoding.encode(actual)
                    outcomes.append(encoded)
                    try progress(phase: "afterCompile", requested: stackBytes, observed: size,
                                 request: request, outcome: encoded)
                }
                let report = ParserStackRun(actualStackBytes: size, isMainThread: Thread.isMainThread,
                                            outcomes: outcomes)
                cell.value.withLock { $0 = .success(report) }
            } catch {
                cell.value.withLock { $0 = .failure(error) }
            }
        }
        worker.name = "SwiftMathEngine B parser stack \(stackBytes) bytes"
        worker.qualityOfService = .userInitiated
        worker.stackSize = stackBytes
        worker.start()
        guard completion.wait(timeout: .now() + 30) == .success else {
            throw ContractError.invalid("Parser worker control timed out; preserve process/watchdog evidence")
        }
        let result = try XCTUnwrap(cell.value.withLock { $0 })
        return try result.get()
    }

    /// Direct flushed test progress survives a later stack-guard crash. No TeX
    /// or parser outcome is fabricated; these events surround the real call.
    static func progress(phase: String, requested: Int, observed: Int,
                         request: CompileRequest? = nil, outcome: Data? = nil) throws {
        var object: [String: Any] = ["phase": phase, "requestedStackBytes": requested,
                                   "actualStackBytes": observed, "isMainThread": Thread.isMainThread]
        if let request {
            object["requestID"] = request.sources.primary.key.documentID
            object["revision"] = request.sources.primary.key.revision
            object["mode"] = request.mode.rawValue
        }
        if let outcome {
            object["outcomeSHA256"] = SHA256.hash(data: outcome).map { String(format: "%02x", $0) }.joined()
        }
        let json = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        let data = Data("B20_PARSER_WORKER_PROGRESS=".utf8) + json + Data([10])
        try data.withUnsafeBytes { buffer in
            guard let base = buffer.baseAddress else { throw ContractError.invalid("Missing progress bytes") }
            var offset = 0
            while offset < buffer.count {
                let written = Darwin.write(STDOUT_FILENO, base.advanced(by: offset), buffer.count - offset)
                if written < 0 && errno == EINTR { continue }
                guard written > 0 else { throw ContractError.invalid("Unable to preserve parser-worker progress") }
                offset += written
            }
        }
    }

    static func record(_ run: ParserStackRun, label: String, requested: Int) throws {
        let object: [String: Any] = ["kind": "actual test-only bounded worker parser observation",
            "label": label, "requestedStackBytes": requested, "actualStackBytes": run.actualStackBytes,
            "isMainThread": run.isMainThread, "compilerCalls": run.outcomes.count,
            "outcomeSHA256": run.outcomes.map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }]
        print("B20_PARSER_WORKER_STACK=" + String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self))
    }

    struct Frozen: Decodable {
        let id: String
        let request: CompileRequest
        let compilation: CompilationAvailability
    }

    static func frozenDeepRows() throws -> [Frozen] {
        // Released actual E19 source records, already present on E. No new
        // catalogue/reference expectation and no evidence-only hidden input.
        let bytes = try PinnedEvidenceStore.read("Evidence/Admission/E19/O301/sources.jsonl", root: root)
        XCTAssertEqual(bytes.count, 7_418_322)
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(digest, "4136bd6d7cf5259cbf80e9c90c564e1313a8eb08e6c80fc57809fd3ae4c32b88")
        let ids: Set<String> = ["e19-o3-paren-deep16", "e19-o3-brace-deep16", "e19-o3-angle-deep16"]
        let decoder = JSONDecoder()
        let rows = try bytes.split(separator: 10).map { try decoder.decode(Frozen.self, from: Data($0)) }
            .filter { ids.contains($0.id) }
        XCTAssertEqual(rows.count, 6)
        XCTAssertEqual(Set(rows.map { $0.id + "." + $0.request.mode.rawValue }).count, 6)
        return rows
    }
}

final class ParserWorkerStackTests: XCTestCase {
    func testFrozenO3Deep16KeepsExactReleasedDocumentsOnLabSizedWorkerStack() throws {
        let rows = try ParserWorkerStack.frozenDeepRows()
        var expected: [Data] = []
        for row in rows {
            guard case .completed(.compiled(let document)) = row.compilation else {
                throw ContractError.invalid("Frozen deep source lacks actual compiled document")
            }
            XCTAssertEqual(document.draft.nodes.count, 68)
            XCTAssertEqual(document.draft.root.rawValue, 0)
            XCTAssertEqual(row.request.budgets.depth, 128)
            expected.append(try InspectionEncoding.encode(CompileOutcome.compiled(document)))
        }
        let actual = try ParserWorkerStack.compile(rows.map(\.request), stackBytes: ParserWorkerStack.boundedBytes)
        XCTAssertFalse(actual.isMainThread)
        XCTAssertGreaterThanOrEqual(actual.actualStackBytes, ParserWorkerStack.boundedBytes)
        XCTAssertLessThanOrEqual(actual.actualStackBytes, ParserWorkerStack.crashRegionBytes)
        XCTAssertEqual(actual.outcomes, expected) // Full source/AST/origin/budget/producer bytes.
        try ParserWorkerStack.record(actual, label: "six-frozen-O3-deep16", requested: ParserWorkerStack.boundedBytes)
    }

    func testBoundedWorkerMatchesLargeStackWithUnchangedBudgetAndFailedCallState() throws {
        let registry = try RegistrySnapshot.featuresPrimaryDotless()
        func request(_ source: String, id: String, budgets: EngineBudgets = .init()) throws -> CompileRequest {
            try .init(sources: .init(primary: .init(key: .init(documentID: id, revision: 1), text: source, profile: .katex019)),
                      registry: registry.identity, mode: .display, budgets: budgets)
        }
        func fractions(_ count: Int) -> String {
            String(repeating: #"\frac{"#, count: count) + "x" + String(repeating: "}{x}", count: count)
        }
        let requests = try [
            request(fractions(32), id: "B20.stack.frac32"),
            request(String(repeating: "{", count: 48) + "x" + String(repeating: "}", count: 48), id: "B20.stack.group48"),
            request(String(repeating: #"\mathbf{"#, count: 16) + "x" + String(repeating: "}", count: 16), id: "B20.stack.font16"),
            request(String(repeating: #"\sqrt{"#, count: 12) + "x" + String(repeating: "}", count: 12), id: "B20.stack.root12"),
            request(#"\left(\frac{x}{x}"#, id: "B20.stack.malformed"),
            request(fractions(16), id: "B20.stack.budget4", budgets: .init(depth: 4)),
            request(String(repeating: "{", count: 256) + "x" + String(repeating: "}", count: 256),
                    id: "B20.stack.safety128", budgets: .init(depth: 4096)),
            request(#"\frac{x}{x}"#, id: "B20.stack.after-rejections")
        ]
        // Both controls are actual workers; a main-thread CLI alone is insufficient.
        let large = try ParserWorkerStack.compile(requests, stackBytes: 8 * 1024 * 1024)
        let bounded = try ParserWorkerStack.compile(requests, stackBytes: ParserWorkerStack.boundedBytes)
        XCTAssertFalse(large.isMainThread)
        XCTAssertFalse(bounded.isMainThread)
        XCTAssertLessThanOrEqual(bounded.actualStackBytes, ParserWorkerStack.crashRegionBytes)
        XCTAssertEqual(large.outcomes, bounded.outcomes)
        for index in [0, 1, 2, 3, 7] {
            guard case .compiled = try JSONDecoder().decode(CompileOutcome.self, from: bounded.outcomes[index]) else {
                throw ContractError.invalid("Admitted worker control rejected: \(index)")
            }
        }
        for (index, code) in [(4, Diagnostic.Code.invalidSyntax), (5, .resourceExhausted), (6, .resourceExhausted)] {
            guard case .rejected(let diagnostics) = try JSONDecoder().decode(CompileOutcome.self, from: bounded.outcomes[index]) else {
                throw ContractError.invalid("Original syntax/budget control accepted")
            }
            XCTAssertEqual(diagnostics.first?.code, code)
        }
        try ParserWorkerStack.record(large, label: "large-worker-control", requested: 8 * 1024 * 1024)
        try ParserWorkerStack.record(bounded, label: "bounded-worker-controls", requested: ParserWorkerStack.boundedBytes)
    }
}
#endif
