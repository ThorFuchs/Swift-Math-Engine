import SwiftMathDigest

/// An opt-in engineering utility for verifying the exact bytes of a fixture.
/// Its disposition will be reviewed during SM02; it is not a mathematical API.
package enum FixtureIntegrity {
    package enum Error: Swift.Error, Equatable, Sendable {
        case malformedExpectedSHA256Hex
    }

    /// Returns whether `bytes` hash to the supplied 64-character lowercase SHA-256.
    /// Throws when the expectation is not exactly 64 ASCII lowercase hex digits.
    package static func matches(bytes: [UInt8], expectedSHA256Hex: String) throws -> Bool {
        let expected = Array(expectedSHA256Hex.utf8)
        guard expected.count == 64, expected.allSatisfy({ (0x30...0x39).contains($0) || (0x61...0x66).contains($0) }) else {
            throw Error.malformedExpectedSHA256Hex
        }
        return Digest.hex(Digest.sha256(bytes)) == expectedSHA256Hex
    }
}
