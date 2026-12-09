import Foundation
import Testing
import SwiftMathContractFixtures

private enum EvidenceReaderControl {
    static var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() }
    static func record(path: String = "Evidence/Archive/never-materialized-e22-control.json",
                       sha: String = "9755adafc4465a6a3666b483342479146d93a916131cdbcd059cc6fa24015821") throws -> PinnedEvidenceStore.Record {
        let data = try JSONSerialization.data(withJSONObject: ["path": path,
            "ref": "f3af11f5049029cbf5ec8bb6074e56c5431a5ceb", "blob": "655b97b66553790b0431c668a81f9de9defdd8c0",
            "bytes": 10711, "sha256": sha, "mode": "100644"])
        return try JSONDecoder().decode(PinnedEvidenceStore.Record.self, from: data)
    }
}

@Test func pinnedEvidenceGitDataAndTwoPassStreamKeepExactOriginalBytes() throws {
    let expected = try Data(contentsOf: EvidenceReaderControl.root.appendingPathComponent("Sources/SwiftMathCatalog/Resources/Admissions/E21_COMPATIBILITY_FRACTIONS_CARD.json"))
    let record = try EvidenceReaderControl.record()
    let actual = try PinnedEvidenceStore.read(record, root: EvidenceReaderControl.root)
    #expect(actual == expected)
    var streamed = Data(), maximumBlock = 0
    try PinnedEvidenceStore.forEachVerifiedChunk(record, root: EvidenceReaderControl.root) { block in
        maximumBlock = max(maximumBlock, block.count); streamed.append(block)
    }
    #expect(streamed == expected && maximumBlock <= 65536)
}

@Test func pinnedEvidenceCorruptPresentBytesAndWrongGitHashRefuse() throws {
    let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("e22-reader-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: scratch) }
    try Data(repeating: 120, count: 10711).write(to: scratch.appendingPathComponent("original.json"))
    do {
        _ = try PinnedEvidenceStore.read(EvidenceReaderControl.record(path: "original.json"), root: scratch)
        Issue.record("Wrong present bytes were accepted")
    } catch { #expect(String(describing: error).contains("hash/length mismatch")) }
    do {
        _ = try PinnedEvidenceStore.read(EvidenceReaderControl.record(sha: String(repeating: "0", count: 64)), root: EvidenceReaderControl.root)
        Issue.record("Wrong immutable Git hash was accepted")
    } catch { #expect(String(describing: error).contains("hash/length mismatch")) }
}
