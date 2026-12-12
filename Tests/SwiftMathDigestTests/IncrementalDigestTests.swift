import Foundation
import XCTest
@testable import SwiftMathDigest
#if canImport(CryptoKit)
import CryptoKit
#endif

final class IncrementalDigestTests: XCTestCase {
    // SM01's approved known answers, not values obtained from the implementation.
    private let vectors: [(String, [UInt8], String)] = [
        ("empty", [], "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
        ("abc", [0x61, 0x62, 0x63], "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
        ("unicode-composed", [0xc3, 0xa9], "4a99557e4033c3539de2eb65472017cad5f9557f7a0625a09f1c3f6e2ba69c4c"),
        ("unicode-decomposed", [0x65, 0xcc, 0x81], "bf12767b0f2a56b2190075bae8169f656e3ce8d6357d4aff184bc6c7ea48f9f6"),
        ("binary-0-255", Array(0...255), "40aff2e9d2d8922e47afd4648e6967497158785fbd1da870e7110266bf944880"),
        ("leading-zero", [0x32, 0x38, 0x36], "00328ce57bbc14b33bd6695bc8eb32cdf2fb5f3a7d89ec14a42825e15d39df60"),
        ("million-a", [UInt8](repeating: 0x61, count: 1_000_000), "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
    ]

    func testKnownAnswersAcrossIncrementalBoundaries() {
        for (id, bytes, expected) in vectors {
            XCTAssertEqual(Digest.hex(Digest.sha256(bytes)), expected, id)
            for size in [1, 55, 56, 63, 64, 65, 4096, 65536] {
                var state = Digest.Accumulator()
                state.update(Data())
                var offset = 0
                while offset < bytes.count {
                    let end = min(offset + size, bytes.count)
                    state.update(Data(bytes[offset..<end]))
                    offset = end
                }
                state.update(Data())
                let result = state.finalize()
                XCTAssertEqual(result.count, 32, id)
                XCTAssertEqual(Digest.hex(result), expected, "\(id), chunk \(size)")
            }
            var irregular = Digest.Accumulator()
            var offset = 0
            var seed: UInt64 = 0x1234_5678
            while offset < bytes.count {
                seed = seed &* 6364136223846793005 &+ 1
                let end = min(offset + Int(seed % 8191) + 1, bytes.count)
                irregular.update(Data(bytes[offset..<end]))
                offset = end
            }
            let result = irregular.finalize()
            XCTAssertEqual(Digest.hex(result), expected, id)
            #if canImport(CryptoKit)
            XCTAssertEqual(result, Array(SHA256.hash(data: bytes)), id)
            #endif
            print("SM023_VECTOR id=\(id) bytes=\(result.map { String(format: "%02x", $0) }.joined(separator: ":")) hex=\(Digest.hex(result))")
        }
    }

    func testIndependentInterleavedAccumulators() {
        var first = Digest.Accumulator()
        var second = Digest.Accumulator()
        first.update(Data([0x61]))
        second.update(Data([0x32, 0x38]))
        first.update(Data([0x62, 0x63]))
        second.update(Data([0x36]))
        let firstDigest = first.finalize()
        let secondDigest = second.finalize()
        XCTAssertEqual(Digest.hex(firstDigest), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(Digest.hex(secondDigest), "00328ce57bbc14b33bd6695bc8eb32cdf2fb5f3a7d89ec14a42825e15d39df60")
    }

    func testChunkOrderAndContentAreSignificant() {
        func hash(_ chunks: [Data]) -> [UInt8] {
            var state = Digest.Accumulator()
            for chunk in chunks { state.update(chunk) }
            return state.finalize()
        }
        let reference = hash([Data("a".utf8), Data("bc".utf8)])
        XCTAssertNotEqual(reference, hash([Data("bc".utf8), Data("a".utf8)]))
        XCTAssertNotEqual(reference, hash([Data("a".utf8)]))
        XCTAssertNotEqual(reference, hash([Data("a".utf8), Data("bd".utf8)]))
    }

    private enum StreamError: Error { case oversized, mismatch }
    private struct StreamObservation { let count: Int; let maxChunk: Int; let digest: String }

    // Qualification-only witness. It never publishes a result before verifying the
    // entire bounded stream; it does not replace or import the donor evidence reader.
    private func verifyStream(_ url: URL, expectedCount: Int, expectedDigest: String,
                              altered: Bool = false, truncate: Bool = false,
                              publish: (StreamObservation) -> Void) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var state = Digest.Accumulator()
        var count = 0
        var maxChunk = 0
        while true {
            let limit = truncate ? min(65_536, max(0, expectedCount - 1 - count)) : 65_536
            if limit == 0 { break }
            guard var data = try handle.read(upToCount: limit), !data.isEmpty else { break }
            if altered && count == 0 { data[data.startIndex] ^= 1 }
            guard data.count <= expectedCount - count else { throw StreamError.oversized }
            count += data.count
            maxChunk = max(maxChunk, data.count)
            state.update(data)
        }
        let digest = Digest.hex(state.finalize())
        guard count == expectedCount, digest == expectedDigest else { throw StreamError.mismatch }
        publish(StreamObservation(count: count, maxChunk: maxChunk, digest: digest))
    }



    /// A generated stream that spans many bounded chunks and ends inside one.
    /// Its digest was computed independently: sha256(bytes(i % 251 for i in 0..<1_000_003)).
    private static let generatedLength = 1_000_003
    private static let generatedDigest = "a7c4bea888022868c93104055fd56077cc81fe9eb624820fe2f717f313188782"

    private func generatedStream() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("sm023-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("stream.bin")
        try Data((0..<Self.generatedLength).map { UInt8($0 % 251) }).write(to: url)
        return url
    }

    func testGeneratedStreamPublishesOnceInBoundedChunks() throws {
        let path = try generatedStream()
        var published = false
        try verifyStream(path, expectedCount: Self.generatedLength, expectedDigest: Self.generatedDigest) { observation in
            published = true
            XCTAssertLessThanOrEqual(observation.maxChunk, 65_536)
            XCTAssertEqual(observation.count, Self.generatedLength)
            XCTAssertEqual(observation.digest, Self.generatedDigest)
        }
        XCTAssertTrue(published)
    }

    func testAlteredTruncatedAndOversizedStreamsNeverPublish() throws {
        let path = try generatedStream()
        let length = Self.generatedLength
        let digest = Self.generatedDigest
        for mode in ["altered", "truncated", "oversized"] {
            var published = false
            XCTAssertThrowsError(try verifyStream(path, expectedCount: mode == "oversized" ? length - 1 : length,
                                                   expectedDigest: digest, altered: mode == "altered",
                                                   truncate: mode == "truncated") { _ in published = true }) { error in
                XCTAssertEqual(error as? StreamError, mode == "oversized" ? .oversized : .mismatch, mode)
            }
            XCTAssertFalse(published, mode)
            print("SM023_REFUSAL id=\(mode) published=false")
        }
    }
}
