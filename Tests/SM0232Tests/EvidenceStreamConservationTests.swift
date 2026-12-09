import Foundation
import XCTest
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import SwiftMathContractFixtures

final class EvidenceStreamConservationTests: XCTestCase {
    private let originalSHA = "0c5c5c759aa8164f9fb53c471ff060903c99edcb520fb7d9cb4bf7a45755f1c2"

    private func record(path: String = "input", bytes: Int = 131073, sha: String? = nil) throws -> PinnedEvidenceStore.Record {
        let data = try JSONSerialization.data(withJSONObject: ["path": path, "bytes": bytes,
            "sha256": sha ?? originalSHA, "blob": String(repeating: "0", count: 40),
            "ref": String(repeating: "0", count: 40), "mode": "100644"])
        return try JSONDecoder().decode(PinnedEvidenceStore.Record.self, from: data)
    }

    private func withRoot(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("sm0232-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data(repeating: 120, count: 131073).write(to: root.appendingPathComponent("input"))
        try body(root)
    }

    func testActualReaderRejectsChangedTruncatedAndOversizedBeforeCallbacks() throws {
        try withRoot { root in
            let path = root.appendingPathComponent("input")
            for bytes in [Data(repeating: 121, count: 131073), Data(repeating: 120, count: 131072), Data(repeating: 120, count: 131074)] {
                try bytes.write(to: path)
                var calls = 0
                XCTAssertThrowsError(try PinnedEvidenceStore.forEachVerifiedChunk(record(), root: root) { _ in calls += 1 })
                XCTAssertEqual(calls, 0)
            }
            var calls = 0
            XCTAssertThrowsError(try PinnedEvidenceStore.forEachVerifiedChunk(record(bytes: 512 * 1024 * 1024 + 1), root: root) { _ in calls += 1 })
            XCTAssertEqual(calls, 0)
        }
    }

    func testActualReaderRejectsMutationDuringConsumptionBeforePublication() throws {
        try withRoot { root in
            var calls = 0, authenticatedPublication = false
            do {
                try PinnedEvidenceStore.forEachVerifiedChunk(record(), root: root) { _ in
                    calls += 1
                    if calls == 1 {
                        let handle = try FileHandle(forWritingTo: root.appendingPathComponent("input"))
                        defer { try? handle.close() }
                        try handle.seek(toOffset: 100000)
                        try handle.write(contentsOf: Data([121]))
                    }
                }
                authenticatedPublication = true
                XCTFail("Mutated input unexpectedly verified")
            } catch {
                XCTAssertTrue(String(describing: error).contains("Evidence stream hash/length mismatch"))
            }
            XCTAssertGreaterThan(calls, 0)
            XCTAssertFalse(authenticatedPublication)
        }
    }

    func testActualReaderPropagatesCallbackErrors() throws {
        enum Stop: Error { case requested }
        try withRoot { root in
            var calls = 0
            XCTAssertThrowsError(try PinnedEvidenceStore.forEachVerifiedChunk(record(), root: root) { _ in
                calls += 1; throw Stop.requested
            }) { XCTAssertTrue($0 is Stop) }
            XCTAssertEqual(calls, 1)
        }
    }

    #if os(Linux)
    func testMissingLocalPinnedEvidenceRetainsLinuxRefusal() throws {
        try withRoot { root in
            try FileManager.default.removeItem(at: root.appendingPathComponent("input"))
            var calls = 0
            XCTAssertThrowsError(try PinnedEvidenceStore.forEachVerifiedChunk(record(), root: root) { _ in calls += 1 }) {
                XCTAssertTrue(String(describing: $0).contains("Retired evidence Git stream unqualified on this platform"))
            }
            XCTAssertEqual(calls, 0)
            XCTAssertThrowsError(try PinnedEvidenceStore.read(record(), root: root)) {
                XCTAssertTrue(String(describing: $0).contains("Retired evidence Git reader is not qualified on this platform"))
            }
        }
    }
    #endif

    func testOriginalK201AndO301ThroughActualBoundedReader() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        for (path, expectedCount, expectedSHA) in [
            ("Evidence/Admission/E18/K201/sources.jsonl", 132095485, "86a0753c9efc4dd328869fcdea63b61419760ed2c806ba7ac81eb147adbcc9f6"),
            ("Evidence/Admission/E19/O301/sources.jsonl", 7418322, "4136bd6d7cf5259cbf80e9c90c564e1313a8eb08e6c80fc57809fd3ae4c32b88")
        ] {
            var independent = SHA256(), count = 0, maximum = 0
            try PinnedEvidenceStore.forEachVerifiedChunk(path, root: root) { chunk in
                maximum = max(maximum, chunk.count); count += chunk.count; independent.update(data: chunk)
            }
            XCTAssertEqual(count, expectedCount)
            XCTAssertLessThanOrEqual(maximum, 65536)
            XCTAssertEqual(independent.finalize().map { String(format: "%02x", $0) }.joined(), expectedSHA)
        }
    }
}
