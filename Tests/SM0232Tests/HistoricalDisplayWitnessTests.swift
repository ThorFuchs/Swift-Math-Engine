import Foundation
import XCTest
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import SwiftMathModel
import SwiftMathFixtureKit
import SwiftMathContractFixtures

final class HistoricalDisplayWitnessTests: XCTestCase {
    func testOriginalSavedDisplayListsMatchIndependentDonorBytes() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let expected = [
            "SM0232_SAVED_DISPLAY corpus=K201 id=k1-overrightarrow-short execution=0 profile=RhoeTeXFeatures.v5 operations=5 bytes=9296 sha256=2ba892e9374ea4062498ff5aad15f16a6d974b9336c69920b48673069c3c78d9",
            "SM0232_SAVED_DISPLAY corpus=K201 id=k1-overrightarrow-short execution=1 profile=RhoeTeXFeatures.v5 operations=5 bytes=9314 sha256=360c42901481c49f053b721cf6f9ab26c2a759d0d696b6d0b8cde0e00bb600e5",
            "SM0232_SAVED_DISPLAY corpus=O301 id=w19-o3-paren-short execution=0 profile=OpenTypeMath.O3.v1 operations=3 bytes=1874 sha256=15365a31f08ed3e8828a52b7a63497b51aa8e42168f9805f99ec9203093cae99",
            "SM0232_SAVED_DISPLAY corpus=O301 id=w19-o3-paren-short execution=1 profile=OpenTypeMath.O3.v1 operations=3 bytes=1873 sha256=ecce791e95b2c3c1445b286ae60f575e3026feae0d6cadd8345f20f5f5ffcf78"
        ]
        var actual: [String] = []
        var captures: [(String, Data)] = []
        for (label, path) in [("K201", "Evidence/Admission/E18/K201/sources.jsonl"), ("O301", "Evidence/Admission/E19/O301/sources.jsonl")] {
            var first = Data(), complete = false
            try PinnedEvidenceStore.forEachVerifiedChunk(path, root: root) { chunk in
                if complete { return }
                if let end = chunk.firstIndex(of: 10) { first.append(chunk[..<end]); complete = true }
                else {
                    first.append(chunk)
                    guard first.count <= 4 * 1024 * 1024 else { throw WitnessError.firstRecordExceedsBound }
                }
            }
            XCTAssertTrue(complete)
            let row = try XCTUnwrap(JSONSerialization.jsonObject(with: first) as? [String: Any])
            let id = try XCTUnwrap(row["id"] as? String)
            let executions = try XCTUnwrap(row["executions"] as? [[String: Any]])
            for (ordinal, object) in executions.enumerated() {
                let evidence = try JSONDecoder().decode(NativeExecutionEvidence.self, from: JSONSerialization.data(withJSONObject: object))
                guard case .laidOut(let layout) = evidence.layout else { throw WitnessError.savedLayoutUnavailable }
                let list = layout.displayList, data = try InspectionEncoding.encode(list)
                let direct = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                let migratedDigest = NativeEvidenceDigest.bytes(data)
                XCTAssertEqual(migratedDigest, direct)
                guard migratedDigest == direct else { throw WitnessError.digestMismatch }
                let name = "\(label)-\(ordinal).json"
                let donor = root.appendingPathComponent("Docs/SM02.3.2/DonorWitness/SavedDisplay").appendingPathComponent(name)
                let donorBytes = try Data(contentsOf: donor)
                XCTAssertEqual(data, donorBytes)
                guard data == donorBytes else { throw WitnessError.donorBytesMismatch }
                captures.append((name, data))
                actual.append("SM0232_SAVED_DISPLAY corpus=\(label) id=\(id) execution=\(ordinal) profile=\(list.profile.rawValue) operations=\(list.operations.count) bytes=\(data.count) sha256=\(direct)")
            }
        }
        XCTAssertEqual(actual, expected)
        if actual == expected {
            if let path = ProcessInfo.processInfo.environment["SM0232_DISPLAY_OUTPUT"] {
                let directory = URL(fileURLWithPath: path, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                for (name, data) in captures { try data.write(to: directory.appendingPathComponent(name), options: .withoutOverwriting) }
            }
            for line in actual { print(line) }
        }
    }

    private enum WitnessError: Error { case firstRecordExceedsBound, savedLayoutUnavailable, digestMismatch, donorBytesMismatch }
}
