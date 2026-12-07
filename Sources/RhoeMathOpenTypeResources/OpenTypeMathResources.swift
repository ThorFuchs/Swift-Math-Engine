import Foundation
import SwiftMathDigest
import RhoeMathModel
import RhoeMathKaTeXResources

/// E-installed original production bytes and notices. No resolver/fallback or
/// native font handles; C performs actual SFNT/MATH/Apple preparation admission.
public enum OpenTypeMathResources {
    public static func manifestData() throws -> Data {
        try bytes("MANIFEST", extension: "json", sha256: OpenTypeMathContract.manifestSHA256)
    }
    public static func stixData() throws -> Data {
        _ = try manifestData()
        return try bytes("STIXTwoMath-Regular", extension: "otf", sha256: OpenTypeMathContract.fontSHA256)
    }
    public static func o3ManifestData() throws -> Data {
        try bytes("O3-MANIFEST", extension: "json", sha256: OpenTypeMathContract.delimiterManifestSHA256)
    }
    public static func o3SemanticMapData() throws -> Data {
        _ = try o3ManifestData()
        return try bytes("O3-SEMANTIC-MAP", extension: "json", sha256: OpenTypeMathContract.delimiterSemanticMapIdentity.digest.hex)
    }
    public static func stixO3Data() throws -> Data {
        _ = try o3SemanticMapData()
        return try stixData()
    }
    /// Source-derived envelope only. This does not prepare a W23 font/provider
    /// or confer native support on any scalar or syntax family.
    public static func w23LogicalMapData() throws -> Data {
        try bytes("W23-LOGICAL-MAP", extension: "json", sha256: OpenTypeW23Contract.logicalMapSHA256)
    }
    public static func w23ManifestData() throws -> Data {
        try bytes("W23-MANIFEST", extension: "json", sha256: OpenTypeW23Contract.manifestSHA256)
    }
    public static func stixW23Data() throws -> Data {
        _ = try w23ManifestData()
        _ = try w23LogicalMapData()
        return try stixData()
    }
    public static func w24LogicalMapData() throws -> Data {
        try bytes("W24-LOGICAL-MAP",extension:"json",sha256:OpenTypeW24Contract.logicalMapSHA256)
    }
    public static func w24ManifestData() throws -> Data {
        try bytes("W24-MANIFEST",extension:"json",sha256:OpenTypeW24Contract.manifestSHA256)
    }
    public static func stixW24Data() throws -> Data {
        _ = try w24ManifestData(); _ = try w24LogicalMapData(); return try stixData()
    }
    public static func w25LogicalMapData() throws -> Data {
        try bytes("W25-LOGICAL-MAP",extension:"json",sha256:OpenTypeW25Contract.logicalMapSHA256)
    }
    public static func w25ManifestData() throws -> Data {
        try bytes("W25-MANIFEST",extension:"json",sha256:OpenTypeW25Contract.manifestSHA256)
    }
    public static func stixW25Data() throws -> Data {
        _ = try w25ManifestData(); _ = try w25LogicalMapData(); return try stixData()
    }
    public static func w26AccentRolesData() throws -> Data {
        try bytes("W26-ACCENT-ROLES",extension:"json",sha256:OpenTypeW26AccentContract.physicalRolesSHA256)
    }
    public static func w26AccentManifestData() throws -> Data {
        try bytes("W26-ACCENT-MANIFEST",extension:"json",sha256:OpenTypeW26AccentContract.manifestSHA256)
    }
    public static func stixW26AccentsData() throws -> Data {
        _ = try w26AccentManifestData(); _ = try w26AccentRolesData()
        return try stixW25Data()
    }
    public static func w26DecorationRolesData() throws -> Data {
        try bytes("W26-DECORATION-ROLES",extension:"json",sha256:OpenTypeW26DecorationContract.decorationRolesSHA256)
    }
    public static func w26DecorationManifestData() throws -> Data {
        try bytes("W26-DECORATION-MANIFEST",extension:"json",sha256:OpenTypeW26DecorationContract.manifestSHA256)
    }
    public static func stixW26DecorationsData() throws -> Data {
        _ = try w26DecorationManifestData(); _ = try w26DecorationRolesData()
        return try stixW26AccentsData()
    }
    public static func w26DotlessLogicalMapData() throws -> Data {
        try bytes("W26-DOTLESS-LOGICAL-MAP",extension:"json",sha256:OpenTypeW26DotlessContract.logicalMapSHA256)
    }
    public static func w26DotlessManifestData() throws -> Data {
        try bytes("W26-DOTLESS-MANIFEST",extension:"json",sha256:OpenTypeW26DotlessContract.manifestSHA256)
    }
    public static func stixW26DotlessData() throws -> Data {
        _ = try w26DotlessManifestData(); _ = try w26DotlessLogicalMapData()
        return try stixW26DecorationsData()
    }
    /// Explicit, independently hashed STIX text-face input. This does not
    /// change the existing math-only resource closure or its default.
    public static func stixTextData(_ face: OpenTypeTextFace) throws -> Data {
        guard OpenTypeTextFace.stixFaces.contains(face) else { throw ContractError.invalid("Not a STIX text face") }
        return try textData(face)
    }
    /// Resolve one exact bundled STIX or KaTeX shared-text face.
    public static func textData(_ face: OpenTypeTextFace) throws -> Data {
        let resource = try face.resource()
        if face.fileName.hasSuffix(".ttf") {
            guard let url = KaTeXFontAssets.fontURL(fileName: face.fileName) else { throw ContractError.invalid("Missing pinned text face") }
            let data = try Data(contentsOf: url)
            guard Digest.hex(Digest.sha256(data)) == resource.binarySHA256.hex else { throw ContractError.invalid("Changed pinned text face") }
            return data
        }
        let name = String(face.fileName.dropLast(4))
        return try bytes(name, extension: "otf", sha256: resource.binarySHA256.hex)
    }
    private static func bytes(_ name: String, extension ext: String, sha256: String) throws -> Data {
        guard let url = Bundle.module.url(forResource: name, withExtension: ext) else { throw ContractError.invalid("Missing admitted OpenType resource") }
        let data = try Data(contentsOf: url)
        guard Digest.hex(Digest.sha256(data)) == sha256 else {
            throw ContractError.invalid("Changed admitted OpenType resource")
        }
        return data
    }
}
