import XCTest
import Foundation
@testable import SwiftMathDigest
#if canImport(CryptoKit)
import CryptoKit
#endif

final class SwiftMathDigestTests: XCTestCase {
    // Membership and expected values are frozen in SM01_ACCEPTANCE.md, independently of the adapter.
    private let vectors: [(String, [UInt8], String)] = [
        ("empty", [], "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
        ("abc", [0x61, 0x62, 0x63], "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
        ("unicode-composed", [0xc3, 0xa9], "4a99557e4033c3539de2eb65472017cad5f9557f7a0625a09f1c3f6e2ba69c4c"),
        ("unicode-decomposed", [0x65, 0xcc, 0x81], "bf12767b0f2a56b2190075bae8169f656e3ce8d6357d4aff184bc6c7ea48f9f6"),
        ("binary-0-255", Array(0...255), "40aff2e9d2d8922e47afd4648e6967497158785fbd1da870e7110266bf944880"),
        ("leading-zero", [0x32, 0x38, 0x36], "00328ce57bbc14b33bd6695bc8eb32cdf2fb5f3a7d89ec14a42825e15d39df60"),
        ("million-a", [UInt8](repeating: 0x61, count: 1_000_000), "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0"),
    ]

    func testKnownAnswersAndProvider() {
        for (id, input, expected) in vectors {
            let bytes = Digest.sha256(input)
            XCTAssertEqual(bytes.count, 32, id)
            XCTAssertEqual(Digest.hex(bytes), expected, id)
            XCTAssertEqual(Digest.sha256(input), bytes, "repeat: \(id)")
            #if canImport(CryptoKit)
            let direct = Array(SHA256.hash(data: input))
            XCTAssertEqual(bytes, direct, "CryptoKit: \(id)")
            print("SM01_DIRECT id=\(id) provider=CryptoKit bytes=\(direct.map { String(format: "%02x", $0) }.joined(separator: ":")) hex=\(Digest.hex(direct))")
            #endif
            print("SM01_VECTOR id=\(id) provider=\(Digest.provider) bytes=\(bytes.map { String(format: "%02x", $0) }.joined(separator: ":")) hex=\(Digest.hex(bytes))")
        }
    }

    func testFoundationDataPreservesExactBytes() {
        let input = Data([0x00, 0xc3, 0xa9, 0xff])
        XCTAssertEqual(Digest.sha256(input), Digest.sha256([0x00, 0xc3, 0xa9, 0xff]))
        XCTAssertEqual(Digest.sha256(Data()), Digest.sha256([]))
        XCTAssertNotEqual(Digest.sha256(input), Digest.sha256(Data([0x00, 0x65, 0xcc, 0x81, 0xff])))
    }

    func testDeterministicChunkBoundaries() {
        for (id, input, _) in vectors {
            for size in [1, 55, 56, 63, 64, 65, 4096] {
                var chunks: [[UInt8]] = []
                var offset = 0
                while offset < input.count {
                    let end = min(offset + size, input.count)
                    chunks.append(Array(input[offset..<end]))
                    offset = end
                }
                XCTAssertEqual(Digest.sha256(chunks: chunks), Digest.sha256(input), "\(id) chunk=\(size)")
            }
        }
    }
}
