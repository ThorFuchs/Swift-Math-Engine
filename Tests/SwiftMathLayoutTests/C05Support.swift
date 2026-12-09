import Foundation
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFixtureKit

enum C05Support {
    struct Metric: Codable {
        let input: String
        let scalar: UInt32
        let face: String
        let depth, height, italic, skew, advance: Double
    }
    struct Focus: Codable {
        let id, source, sourceSHA256: String
        let displayMode: Bool
        let heightEm, depthEm: Double
    }
    struct Reference: Decodable {
        let sourcePin, inventorySHA256: String
        let ordinaryCount: Int
        let metrics: [Metric]
        let focus: [Focus]
    }
    static func reference() throws -> Reference {
        let data = try Data(contentsOf: C04Support.repository.appendingPathComponent(
            "Coordination/W01/Outbox/C/C05/Reference/expectations.json"))
        let reference = try JSONDecoder().decode(Reference.self, from: data)
        guard reference.sourcePin == EngineContract.katexCommit, reference.ordinaryCount == 62,
              reference.inventorySHA256 == "58781d8b4422cc7a63f0abab0f833c67f586aadbd8d9b9d8a15ea98150c416bc",
              Set(reference.metrics.map(\.scalar)) == Set(Array(UInt32(65)...90) + Array(UInt32(97)...122) + Array(UInt32(48)...57)) else {
            throw ContractError.invalid("C05 expectation scope/pin mismatch")
        }
        for focus in reference.focus {
            guard NativeEvidenceDigest.bytes(Data(focus.source.utf8)) == focus.sourceSHA256 else {
                throw ContractError.invalid("C05 control source changed")
            }
        }
        let upstream = try Data(contentsOf: C04Support.repository.appendingPathComponent("ThirdParty/KaTeX/Source/src/fontMetricsData.js"))
        guard NativeEvidenceDigest.bytes(upstream) == "1e72fc6b451a565e60b1eb7e89f4738eb74f35edfcf3c9c273015700b42ae04d" else {
            throw ContractError.invalid("Actual upstream metric bytes changed")
        }
        return reference
    }
    static func candidate() throws -> RegistrySnapshot {
        let data = try Data(contentsOf: C04Support.repository.appendingPathComponent("Specs/A04/registry.candidate.json"))
        let hash = "56976dafd4cea06a153bf2206960e8cb2ea224409455ae37db2682f80347a05c"
        guard NativeEvidenceDigest.bytes(data) == hash else { throw ContractError.invalid("Exact A04 bytes changed") }
        return try .init(identity: .init(revision: "A04.ordinary-ascii.candidate.v1", digest: SHA256Digest(hash)),
                         manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    static func contexts() throws -> [(String, RegistrySnapshot)] {
        [("candidate", try candidate()), ("E06-input", try RegistrySnapshot.ordinaryASCII())]
    }
    static func write<T: Encodable>(_ value: T, named name: String) throws {
        guard let path = ProcessInfo.processInfo.environment["RHOE_C05_EVIDENCE_DIR"] else { return }
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try InspectionEncoding.encode(value).write(to: url.appendingPathComponent(name))
    }
    /// Comparison copies only; actual records retain every original node link.
    static func geometry(_ list: DisplayList) -> [DisplayOperation] {
        list.operations.map { op in
            switch op {
            case .glyphs(let r): .glyphs(.init(font: r.font, pointSize: r.pointSize, glyphs: r.glyphs, node: nil))
            case .fillRule(let r, _): .fillRule(r, node: nil)
            case .fillPath(let p, _): .fillPath(p, node: nil)
            default: op
            }
        }
    }
}
