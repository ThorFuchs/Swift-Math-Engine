import Foundation
import SwiftMathDigest
import SwiftMathModel

/// E-installed original production bytes and notices. No resolver/fallback or
/// native font handles; C performs actual SFNT/MATH/Apple preparation admission.
package enum OpenTypeMathResources {
    package static func manifestData() throws -> Data {
        try bytes("MANIFEST", extension: "json", sha256: OpenTypeMathContract.manifestSHA256)
    }
    package static func stixData() throws -> Data {
        _ = try manifestData()
        return try bytes("STIXTwoMath-Regular", extension: "otf", sha256: OpenTypeMathContract.fontSHA256)
    }
    package static func o3ManifestData() throws -> Data {
        try bytes("O3-MANIFEST", extension: "json", sha256: OpenTypeMathContract.delimiterManifestSHA256)
    }
    package static func o3SemanticMapData() throws -> Data {
        _ = try o3ManifestData()
        return try bytes("O3-SEMANTIC-MAP", extension: "json", sha256: OpenTypeMathContract.delimiterSemanticMapIdentity.digest.hex)
    }
    package static func stixO3Data() throws -> Data {
        _ = try o3SemanticMapData()
        return try stixData()
    }
    /// Source-derived envelope only. This does not prepare a W23 font/provider
    /// or confer native support on any scalar or syntax family.
    package static func w23LogicalMapData() throws -> Data {
        try bytes("W23-LOGICAL-MAP", extension: "json", sha256: OpenTypeW23Contract.logicalMapSHA256)
    }
    package static func w23ManifestData() throws -> Data {
        try bytes("W23-MANIFEST", extension: "json", sha256: OpenTypeW23Contract.manifestSHA256)
    }
    package static func stixW23Data() throws -> Data {
        _ = try w23ManifestData()
        _ = try w23LogicalMapData()
        return try stixData()
    }
    package static func w24LogicalMapData() throws -> Data {
        try bytes("W24-LOGICAL-MAP",extension:"json",sha256:OpenTypeW24Contract.logicalMapSHA256)
    }
    package static func w24ManifestData() throws -> Data {
        try bytes("W24-MANIFEST",extension:"json",sha256:OpenTypeW24Contract.manifestSHA256)
    }
    package static func stixW24Data() throws -> Data {
        _ = try w24ManifestData(); _ = try w24LogicalMapData(); return try stixData()
    }
    package static func w25LogicalMapData() throws -> Data {
        try bytes("W25-LOGICAL-MAP",extension:"json",sha256:OpenTypeW25Contract.logicalMapSHA256)
    }
    package static func w25ManifestData() throws -> Data {
        try bytes("W25-MANIFEST",extension:"json",sha256:OpenTypeW25Contract.manifestSHA256)
    }
    package static func stixW25Data() throws -> Data {
        _ = try w25ManifestData(); _ = try w25LogicalMapData(); return try stixData()
    }
    package static func w26AccentRolesData() throws -> Data {
        try bytes("W26-ACCENT-ROLES",extension:"json",sha256:OpenTypeW26AccentContract.physicalRolesSHA256)
    }
    package static func w26AccentManifestData() throws -> Data {
        try bytes("W26-ACCENT-MANIFEST",extension:"json",sha256:OpenTypeW26AccentContract.manifestSHA256)
    }
    package static func stixW26AccentsData() throws -> Data {
        _ = try w26AccentManifestData(); _ = try w26AccentRolesData()
        return try stixW25Data()
    }
    package static func w26DecorationRolesData() throws -> Data {
        try bytes("W26-DECORATION-ROLES",extension:"json",sha256:OpenTypeW26DecorationContract.decorationRolesSHA256)
    }
    package static func w26DecorationManifestData() throws -> Data {
        try bytes("W26-DECORATION-MANIFEST",extension:"json",sha256:OpenTypeW26DecorationContract.manifestSHA256)
    }
    package static func stixW26DecorationsData() throws -> Data {
        _ = try w26DecorationManifestData(); _ = try w26DecorationRolesData()
        return try stixW26AccentsData()
    }
    package static func w26DotlessLogicalMapData() throws -> Data {
        try bytes("W26-DOTLESS-LOGICAL-MAP",extension:"json",sha256:OpenTypeW26DotlessContract.logicalMapSHA256)
    }
    package static func w26DotlessManifestData() throws -> Data {
        try bytes("W26-DOTLESS-MANIFEST",extension:"json",sha256:OpenTypeW26DotlessContract.manifestSHA256)
    }
    package static func stixW26DotlessData() throws -> Data {
        _ = try w26DotlessManifestData(); _ = try w26DotlessLogicalMapData()
        return try stixW26DecorationsData()
    }
    /// Explicit, independently hashed STIX text-face input. This does not
    /// change the existing math-only resource closure or its default.
    package static func stixTextData(_ face: OpenTypeTextFace) throws -> Data {
        let resource = try face.resource()
        let name = String(face.fileName.dropLast(4))
        return try bytes(name, extension: "otf", sha256: resource.binarySHA256.hex)
    }
    /// The pinned math font of a face, after its selection's manifest and
    /// logical maps (the STIX Two loaders above, unchanged, for .stixTwo).
    package static func mathData(_ face: OpenTypeMathFace, _ selection: OpenTypeMathFace.Selection) throws -> Data {
        guard face != .stixTwo else {
            switch selection {
            case .w24: return try stixW24Data()
            case .w25: return try stixW25Data()
            case .accents: return try stixW26AccentsData()
            case .decorations: return try stixW26DecorationsData()
            case .dotless: return try stixW26DotlessData()
            }
        }
        // Each selection's manifest, as the STIX chain: dotless needs decorations, which need accents, then W25.
        let chain: [OpenTypeMathFace.Selection] = switch selection {
        case .w24: [.w24]
        case .w25: [.w25]
        case .accents: [.accents, .w25]
        case .decorations: [.decorations, .accents, .w25]
        case .dotless: [.dotless, .decorations, .accents, .w25]
        }
        for item in chain {
            _ = try bytes(face.resourcePrefix + manifestName(item), extension: "json", sha256: face.manifestSHA256(item))
        }
        _ = try selection == .w24 ? w24LogicalMapData() : w25LogicalMapData()
        if selection == .dotless { _ = try w26DotlessLogicalMapData() }
        if selection != .w24 && selection != .w25 { _ = try accentRolesData(face) }
        if selection == .decorations || selection == .dotless { _ = try decorationRolesData(face) }
        let font = try face.font()
        return try bytes(face.fontResourceName, extension: "otf", sha256: font.binarySHA256.hex)
    }
    private static func manifestName(_ selection: OpenTypeMathFace.Selection) -> String {
        switch selection {
        case .w24: "W24-MANIFEST"
        case .w25: "W25-MANIFEST"
        case .accents: "W26-ACCENT-MANIFEST"
        case .decorations: "W26-DECORATION-MANIFEST"
        case .dotless: "W26-DOTLESS-MANIFEST"
        }
    }
    package static func accentRolesData(_ face: OpenTypeMathFace) throws -> Data {
        try bytes(face.resourcePrefix + "W26-ACCENT-ROLES", extension: "json", sha256: face.accentRoles.sha256)
    }
    package static func decorationRolesData(_ face: OpenTypeMathFace) throws -> Data {
        try bytes(face.resourcePrefix + "W26-DECORATION-ROLES", extension: "json", sha256: face.decorationRoles.sha256)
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
