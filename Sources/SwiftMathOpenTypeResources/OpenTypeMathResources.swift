import Foundation
import SwiftMathDigest
import SwiftMathModel

/// E-installed original production bytes and notices. No resolver/fallback or
/// native font handles; C performs actual SFNT/MATH/Apple preparation admission.
package enum OpenTypeMathResources {
    package static func manifestData() throws -> Data {
        try bytes("MANIFEST", extension: "json", sha256: OpenTypeMathContract.manifestSHA256)
    }
    package static func stixData() throws -> Data { try mathData(.stixTwo) }
    /// The logical map both math faces share.
    package static func logicalMapData() throws -> Data {
        try bytes("LOGICAL-MAP", extension: "json", sha256: OpenTypeW26DotlessContract.logicalMapSHA256)
    }
    /// A face's one resource manifest, naming its font, the logical map and its role files.
    package static func layoutManifestData(_ face: OpenTypeMathFace) throws -> Data {
        try bytes(face.resourcePrefix + "LAYOUT-MANIFEST", extension: "json", sha256: face.manifestSHA256)
    }
    /// Checks a face's manifest, logical map and role files, the inputs that go with its math font.
    package static func checkLayoutResources(_ face: OpenTypeMathFace) throws {
        if face == .stixTwo { _ = try manifestData() }
        _ = try layoutManifestData(face)
        _ = try logicalMapData()
        _ = try accentRolesData(face)
        _ = try decorationRolesData(face)
    }
    /// Explicit, independently hashed STIX text-face input. This does not
    /// change the existing math-only resource closure or its default.
    package static func stixTextData(_ face: OpenTypeTextFace) throws -> Data {
        let resource = try face.resource()
        let name = String(face.fileName.dropLast(4))
        return try bytes(name, extension: "otf", sha256: resource.binarySHA256.hex)
    }
    /// The pinned math font of a face, after its manifest, logical map and role files.
    package static func mathData(_ face: OpenTypeMathFace) throws -> Data {
        try checkLayoutResources(face)
        let font = try face.font()
        return try bytes(face.fontResourceName, extension: "otf", sha256: font.binarySHA256.hex)
    }
    package static func accentRolesData(_ face: OpenTypeMathFace) throws -> Data {
        try bytes(face.resourcePrefix + "ACCENT-ROLES", extension: "json", sha256: face.accentRoles.sha256)
    }
    package static func decorationRolesData(_ face: OpenTypeMathFace) throws -> Data {
        try bytes(face.resourcePrefix + "DECORATION-ROLES", extension: "json", sha256: face.decorationRoles.sha256)
    }
    /// Any pinned text face: STIX Two Text and IBM Plex Serif, Sans and Mono.
    package static func textData(_ face: OpenTypeTextFace) throws -> Data { try stixTextData(face) }

    /// Packaged resources are read and hash-checked once per process.
    private static func bytes(_ name: String, extension ext: String, sha256: String) throws -> Data {
        let key = name + "." + ext + "#" + sha256
        if let cached = VerifiedBytes.shared.get(key) { return cached }
        guard let url = Bundle.module.url(forResource: name, withExtension: ext) else { throw ContractError.invalid("Missing admitted OpenType resource") }
        let data = try Data(contentsOf: url)
        guard Digest.hex(Digest.sha256(data)) == sha256 else {
            throw ContractError.invalid("Changed admitted OpenType resource")
        }
        VerifiedBytes.shared.set(key, data)
        return data
    }
}

private final class VerifiedBytes: @unchecked Sendable {
    static let shared = VerifiedBytes()
    private let lock = NSLock()
    private var values: [String: Data] = [:]
    func get(_ key: String) -> Data? { lock.lock(); defer { lock.unlock() }; return values[key] }
    func set(_ key: String, _ value: Data) { lock.lock(); values[key] = value; lock.unlock() }
}
