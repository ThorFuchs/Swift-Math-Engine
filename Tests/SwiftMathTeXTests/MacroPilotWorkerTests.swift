#if os(macOS)
import Foundation
import Dispatch
import Darwin
import CryptoKit
import Synchronization
import XCTest
import SwiftMathModel
import SwiftMathCatalog
@testable import SwiftMathTeX

private struct MacroWorkerOutcome: Sendable {
    let actualStack: Int
    let mainThread: Bool
    let semantic: String
}
private final class MacroWorkerBox: Sendable {
    let value = Mutex<Result<MacroWorkerOutcome, any Error>?>(nil)
}

/// Invoked in a fresh SwiftPM test process for each case and stack mode.
/// It exercises the internal inspection pilot, not public macro compilation.
final class MacroPilotWorkerTests: XCTestCase {
    func testCrashIsolatedMacroPilotWorker() throws {
        let env = ProcessInfo.processInfo.environment
        guard let directory = env["RHOE_S2_MACRO_WORKER_DIR"],
              let name = env["RHOE_S2_MACRO_WORKER_CASE"],
              let mode = env["RHOE_S2_MACRO_WORKER_STACK"],
              let sourceSHA = env["RHOE_S2_MACRO_WORKER_SOURCE"],
              let binarySHA = env["RHOE_S2_MACRO_WORKER_BINARY"] else {
            throw XCTSkip("Crash-isolated macro worker is run only by its explicit host harness")
        }
        guard ["simple", "parameter", "recursive", "scoped", "nested", "brace", "brace-dots", "brace-dots-text"].contains(name), ["small", "natural"].contains(mode),
              sourceSHA.utf8.count == 40, binarySHA.utf8.count == 64 else {
            throw ContractError.invalid("Invalid macro worker request")
        }
        let output = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let cell = MacroWorkerBox(), semaphore = DispatchSemaphore(value: 0)
        let thread = Thread {
            defer { semaphore.signal() }
            do {
                let stack = Int(pthread_get_stacksize_np(pthread_self()))
                guard let binary = Bundle(for: MacroPilotWorkerTests.self).executableURL else {
                    throw ContractError.invalid("Missing loaded test bundle binary")
                }
                let actualBinarySHA = SHA256.hash(data: try Data(contentsOf: binary))
                    .map { String(format: "%02x", $0) }.joined()
                guard actualBinarySHA == binarySHA else { throw ContractError.invalid("Loaded test binary identity differs") }
                var threadID: UInt64 = 0
                guard pthread_threadid_np(nil, &threadID) == 0 else { throw ContractError.invalid("Missing worker thread identity") }
                let identity: [String: Any] = ["case": name, "stackMode": mode,
                    "requestedStackBytes": mode == "small" ? (524_288 as Any) : (NSNull() as Any),
                    "actualStackBytes": stack, "threadID": threadID,
                    "isMainThread": Thread.isMainThread, "pid": Int(getpid()),
                    "sourceSHA": sourceSHA, "binarySHA256": actualBinarySHA, "binaryPath": binary.path]
                try Self.journal(output, event: "CASE_START", fields: identity)
                guard !Thread.isMainThread, mode != "small" || (stack >= 524_288 && stack <= 544 * 1024) else {
                    throw ContractError.invalid("Worker stack or thread is outside the selected model")
                }
                let text: String
                switch name {
                case "simple": text = "\\def\\f{x}\\f"
                case "parameter": text = "\\def\\f#1{#1+#1}\\f{x}"
                case "scoped": text = "\\def\\f{x}{\\def\\f{y}\\f}\\f"
                case "nested": text = "\\def\\g#1{#1+#1}\\def\\f{\\g}\\f{x}"
                case "brace": text = "\\def\\b{\\overbrace{x}^{n}}\\b"
                case "brace-dots": text = "\\underbrace{x_1+\\cdots+x_n}_{S}"
                case "brace-dots-text": text = "\\overbrace{a+\\cdots+a}^{n\\text{ terms}}"
                default: text = "\\def\\f{\\f}\\f"
                }
                func parser(_ input: String, budgets: EngineBudgets) throws -> CompatibilityParser {
                    let source = SourceDocument(key: .init(documentID: "macro-worker-" + name, revision: 1),
                                                text: input, profile: W24Contract.sourceProfile)
                    let registry = try RegistrySnapshot.w24EverydaySource()
                    let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity,
                                                     mode: .inline, budgets: budgets)
                    return try CompatibilityParser(request: request, registry: registry,
                        lexer: .init(bytes: Array(input.utf8), tokenBudget: budgets.tokens),
                        compilerRevision: W24Contract.compilerProducer, fontRecipes: [:])
                }
                let draft: NotationDraft
                let semantic: String
                if name == "recursive" {
                    do {
                        _ = try parser(text, budgets: .init(expansionSteps: 3)).runMacroPilot()
                        throw ContractError.invalid("Recursive pilot unexpectedly succeeded")
                    } catch let failure as TextMacroWorkBudget.Failure {
                        guard failure.dimension == .expansionSteps else { throw failure }
                    }
                    draft = try parser("x", budgets: .init()).runMacroPilot().draft
                    semantic = "expansionBudgetRejectedThenRecovered"
                } else if name == "brace" || name == "brace-dots" || name == "brace-dots-text" {
                    draft = try parser(text, budgets: .init()).runMacroPilot(scriptsEnabled: true, structuresEnabled: true,
                        extendedStructuresEnabled: true, bracePilotEnabled: true, centeredDotsPilotEnabled: name != "brace",
                        authoredTextPilotEnabled: name == "brace-dots-text").draft
                    guard draft.nodes.contains(where: { node in
                        if case .scripts(_, let lower, let upper, .limits) = node.kind {
                            return (lower ?? upper).map { $0.rawValue < node.id.rawValue } ?? false
                        }
                        return false
                    }) else { throw ContractError.invalid("Macro brace worker lacks the actual limits attachment") }
                    semantic = "internalBraceDraft"
                } else {
                    draft = try parser(text, budgets: .init()).runMacroPilot().draft
                    semantic = "internalDraft"
                }
                let atoms = draft.nodes.compactMap { node -> String? in
                    if case .atom(let text, _, _, _) = node.kind { return text }
                    return nil
                }
                let expected = name == "brace-dots-text" ? ["a", "+", "⋯", "+", "a", "n", "\u{00a0}", "t", "e", "r", "m", "s"] : name == "brace-dots" ? ["x", "1", "+", "⋯", "+", "x", "n", "S"] : name == "brace" ? ["x", "n"] : name == "parameter" || name == "nested" ? ["x", "+", "x"] :
                    name == "scoped" ? ["y", "x"] : ["x"]
                guard atoms == expected, draft.producer == .compatibilityCompiler(revision: "S2.B.macro.internal-pilot.v1") else {
                    throw ContractError.invalid("Macro worker draft mismatch")
                }
                let bytes = try InspectionEncoding.encode(draft)
                let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
                try bytes.write(to: output.appendingPathComponent("draft.json"), options: .atomic)
                var end = identity
                end["semantic"] = semantic; end["draftSHA256"] = digest
                try Self.journal(output, event: "CASE_END", fields: end)
                cell.value.withLock { $0 = .success(.init(actualStack: stack, mainThread: Thread.isMainThread, semantic: semantic)) }
            } catch { cell.value.withLock { $0 = .failure(error) } }
        }
        thread.name = "SwiftMathEngine S2 macro pilot " + name
        if mode == "small" { thread.stackSize = 524_288 }
        thread.start()
        guard semaphore.wait(timeout: .now() + 30) == .success else { throw ContractError.invalid("Macro worker timed out") }
        let value = try XCTUnwrap(cell.value.withLock { $0 })
        let outcome = try value.get()
        XCTAssertFalse(outcome.mainThread)
        XCTAssertGreaterThanOrEqual(outcome.actualStack, 524_288)
        XCTAssertEqual(outcome.semantic, name == "recursive" ? "expansionBudgetRejectedThenRecovered" : ["brace", "brace-dots", "brace-dots-text"].contains(name) ? "internalBraceDraft" : "internalDraft")
    }

    private static func journal(_ directory: URL, event: String, fields: [String: Any]) throws {
        var record = fields; record["event"] = event
        let bytes = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]) + Data([10])
        let path = directory.appendingPathComponent("journal.jsonl")
        if !FileManager.default.fileExists(atPath: path.path) {
            guard FileManager.default.createFile(atPath: path.path, contents: nil) else {
                throw ContractError.invalid("Cannot create macro worker journal")
            }
        }
        let file = try FileHandle(forWritingTo: path)
        defer { try? file.close() }
        try file.seekToEnd(); try file.write(contentsOf: bytes); try file.synchronize()
    }
}
#endif
