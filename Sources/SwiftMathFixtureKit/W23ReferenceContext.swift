import Foundation
import SwiftMathModel

/// Exact opt-in comparison context. A checked declaration is not a browser run.
package struct W23ReferenceContext: Codable, Hashable, Sendable {
    package static let bootstrapProtocol = "L22.reference-bootstrap.w23.v1"
    package static let optionsDigest = "4671e119b9f134de8cf27620fb488eab33bb78b657d4cbc890ddbdc85b82bc7f"
    package static let assetManifestDigest = "1bc042e0037b52954f30a5cf94dabe62d5d2eb47199940222cdac71f89659432"
    package let sourceProfile: SourceProfile
    package let katexVersion, upstreamCommit, optionsRevision: String
    package let optionsSHA256, assetManifestSHA256: SHA256Digest

    private init(options: SHA256Digest, assets: SHA256Digest) {
        sourceProfile = W23Contract.sourceProfile; katexVersion = W23Contract.katexVersion
        upstreamCommit = W23Contract.katexCommit; optionsRevision = "W23.ComparisonPinOptions.v1"
        optionsSHA256 = options; assetManifestSHA256 = assets
    }
    package static func current() throws -> Self {
        _ = try optionsData(); _ = try assetManifestData()
        return try .init(options: SHA256Digest(optionsDigest), assets: SHA256Digest(assetManifestDigest))
    }
    package static func optionsData() throws -> Data {
        try resource("w23-reference-options-v1", expected: optionsDigest)
    }
    package static func assetManifestData() throws -> Data {
        try resource("w23-reference-asset-manifest", expected: assetManifestDigest)
    }
    private static func resource(_ name: String, expected: String) throws -> Data {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
            throw ContractError.invalid("Missing exact W23 reference configuration")
        }
        let data = try Data(contentsOf: url)
        guard NativeEvidenceDigest.bytes(data) == expected else { throw ContractError.invalid("W23 reference configuration bytes differ") }
        return data
    }
    private enum CodingKeys: String, CodingKey {
        case sourceProfile, katexVersion, upstreamCommit, optionsRevision, optionsSHA256, assetManifestSHA256
    }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), expected = try Self.current()
        guard try c.decode(SourceProfile.self, forKey: .sourceProfile) == expected.sourceProfile,
              try c.decode(String.self, forKey: .katexVersion) == expected.katexVersion,
              try c.decode(String.self, forKey: .upstreamCommit) == expected.upstreamCommit,
              try c.decode(String.self, forKey: .optionsRevision) == expected.optionsRevision,
              try c.decode(SHA256Digest.self, forKey: .optionsSHA256) == expected.optionsSHA256,
              try c.decode(SHA256Digest.self, forKey: .assetManifestSHA256) == expected.assetManifestSHA256 else {
            throw ContractError.invalid("Unreleased W23 reference pin/options/assets context")
        }
        self = expected
    }
}

/// Full current-request key, including source bytes, not just a caller's digest.
/// A saved key never grants a live token, source epoch, bootstrap or publication.
package struct W23ReferenceRequestIdentity: Codable, Hashable, Sendable {
    package let referenceContext: W23ReferenceContext
    package let request: CompileRequest
    package let token: RequestToken
    package let instanceID, fixtureID: String
    package let sourceEpoch: UInt64
    package let nativeProfile: LayoutProfile
    package let fontSizeCSSPixels: Double
    package let dark: Bool
    package init(referenceContext: W23ReferenceContext, request: CompileRequest, token: RequestToken,
                instanceID: String, fixtureID: String, sourceEpoch: UInt64, nativeProfile: LayoutProfile,
                fontSizeCSSPixels: Double, dark: Bool) throws {
        let common = request.registry == (try W23Contract.sourceRegistry)
            && [.rhoeTeXW23,.openTypeW23].contains(nativeProfile)
        let everyday = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXW24,.openTypeW24,.openTypeW25,.openTypeW25V5,.openTypeRC1BraceLabelsV1].contains(nativeProfile)
        // An explicit shared candidate has its own layout identity. It is not
        // an admitted W24 binding; the Lab must independently keep its live
        // shared job current before accepting any reference observation.
        let sharedV3 = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXMacroSharedV3, .openTypeMacroSharedV3].contains(nativeProfile)
        let sharedV4 = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXMacroSharedV4, .openTypeMacroSharedV4].contains(nativeProfile)
        let sharedV5 = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXMacroSharedV5, .openTypeMacroSharedV5].contains(nativeProfile)
        let sharedV6 = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXMacroSharedV6, .openTypeMacroSharedV6].contains(nativeProfile)
        let sharedV7 = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXMacroSharedV7, .openTypeMacroSharedV7].contains(nativeProfile)
        let sharedV8 = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXMacroSharedV8, .openTypeMacroSharedV8].contains(nativeProfile)
        let sharedV9 = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXMacroSharedV9, .openTypeMacroSharedV9].contains(nativeProfile)
        let sharedV10 = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXMacroSharedV10, .openTypeMacroSharedV10].contains(nativeProfile)
        let sharedV11 = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXMacroSharedV11, .openTypeMacroSharedV11].contains(nativeProfile)
        let sharedV12 = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXMacroSharedV12, .openTypeMacroSharedV12].contains(nativeProfile)
        let sharedV13 = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXMacroSharedV13, .openTypeMacroSharedV13].contains(nativeProfile)
        let sharedV15 = request.registry == (try W24Contract.sourceRegistry)
            && [.rhoeTeXMacroSharedV15, .openTypeMacroSharedV15].contains(nativeProfile)
        guard referenceContext == (try W23ReferenceContext.current()),
              common || everyday || sharedV3 || sharedV4 || sharedV5 || sharedV6 || sharedV7 || sharedV8 || sharedV9 || sharedV10 || sharedV11 || sharedV12 || sharedV13 || sharedV15,
              request.sources.primary.profile == W23Contract.sourceProfile, request.sources.definitions.isEmpty,
              request.sources.primary.text.utf8.count <= 65_536,
              !token.id.isEmpty, !instanceID.isEmpty, !fixtureID.isEmpty,
              instanceID.utf8.count <= 256, fixtureID.utf8.count <= 256,
              fontSizeCSSPixels.isFinite, fontSizeCSSPixels > 0 else {
            throw ContractError.invalid("W23 reference key requires its exact source/context and current presentation request")
        }
        self.referenceContext = referenceContext; self.request = request; self.token = token
        self.instanceID = instanceID; self.fixtureID = fixtureID; self.sourceEpoch = sourceEpoch
        self.nativeProfile = nativeProfile; self.fontSizeCSSPixels = fontSizeCSSPixels; self.dark = dark
    }
    private enum CodingKeys: String, CodingKey {
        case referenceContext, request, token, instanceID, fixtureID, sourceEpoch, nativeProfile, fontSizeCSSPixels, dark
    }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(referenceContext: c.decode(W23ReferenceContext.self, forKey: .referenceContext),
            request: c.decode(CompileRequest.self, forKey: .request), token: c.decode(RequestToken.self, forKey: .token),
            instanceID: c.decode(String.self, forKey: .instanceID), fixtureID: c.decode(String.self, forKey: .fixtureID),
            sourceEpoch: c.decode(UInt64.self, forKey: .sourceEpoch), nativeProfile: c.decode(LayoutProfile.self, forKey: .nativeProfile),
            fontSizeCSSPixels: c.decode(Double.self, forKey: .fontSizeCSSPixels), dark: c.decode(Bool.self, forKey: .dark))
    }
}

/// Byte-verification evidence only; reopening this value is not a new file check.
package struct W23ReferenceAssetVerification: Codable, Equatable, Sendable {
    package let rootPath: String
    package let manifestSHA256: SHA256Digest
    package let verifiedFileCount, fontFileCount, CSSFontFaceCount: Int
    fileprivate init(root: URL) throws {
        rootPath = root.path; manifestSHA256 = try SHA256Digest(W23ReferenceContext.assetManifestDigest)
        verifiedFileCount = 62; fontFileCount = 60; CSSFontFaceCount = 20
    }
    private enum CodingKeys: String, CodingKey { case rootPath, manifestSHA256, verifiedFileCount, fontFileCount, CSSFontFaceCount }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rootPath = try c.decode(String.self, forKey: .rootPath)
        manifestSHA256 = try c.decode(SHA256Digest.self, forKey: .manifestSHA256)
        verifiedFileCount = try c.decode(Int.self, forKey: .verifiedFileCount)
        fontFileCount = try c.decode(Int.self, forKey: .fontFileCount)
        CSSFontFaceCount = try c.decode(Int.self, forKey: .CSSFontFaceCount)
        guard !rootPath.isEmpty, manifestSHA256.hex == W23ReferenceContext.assetManifestDigest,
              verifiedFileCount == 62, fontFileCount == 60, CSSFontFaceCount == 20 else {
            throw ContractError.invalid("Saved W23 reference asset evidence identity differs")
        }
    }
}

package enum W23ReferenceAssetValidator {
    private struct Manifest: Decodable {
        struct File: Decodable { let path: String; let bytes: Int; let sha256: String }
        let files: [File]
        let fontFiles, CSSFontFaces: Int
    }
    /// Check the named path itself and every ancestor, rather than resolving a
    /// symlink and silently verifying a different asset location. Callers using
    /// a platform alias can explicitly select its canonical directory first.
    private static func requireDirectoryChain(_ directory: URL) throws {
        var current = URL(fileURLWithPath: "/", isDirectory: true)
        for part in directory.pathComponents where part != "/" {
            guard part != ".", part != ".." else { throw ContractError.invalid("Indirect W23 asset directory") }
            current.appendPathComponent(part, isDirectory: true)
            let attributes = try FileManager.default.attributesOfItem(atPath: current.path)
            guard attributes[.type] as? FileAttributeType == .typeDirectory else {
                throw ContractError.invalid("W23 asset root/ancestor is indirect or not a directory: " + current.path)
            }
        }
    }
    private static func requireRegularFile(_ url: URL) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw ContractError.invalid("W23 asset is missing, indirect or not a regular original")
        }
    }
    package static func verify(katexDirectory root: URL) throws -> W23ReferenceAssetVerification {
        guard root.isFileURL else { throw ContractError.invalid("W23 assets require local original bytes") }
        try requireDirectoryChain(root)
        let expected = try W23ReferenceContext.assetManifestData()
        let manifest = try JSONDecoder().decode(Manifest.self, from: expected)
        let manifestURL = root.appendingPathComponent("asset-manifest.json")
        try requireRegularFile(manifestURL)
        guard try Data(contentsOf: manifestURL) == expected,
              manifest.files.count == 62, manifest.fontFiles == 60, manifest.CSSFontFaces == 20 else {
            throw ContractError.invalid("W23 original asset manifest differs")
        }
        var paths = Set<String>()
        var directories = Set<String>()
        for file in manifest.files {
            let parts = file.path.split(separator: "/", omittingEmptySubsequences: false)
            guard !file.path.hasPrefix("/"), !file.path.contains("\\"), !parts.isEmpty,
                  parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }), paths.insert(file.path).inserted else {
                throw ContractError.invalid("Unsafe/duplicate W23 asset path")
            }
            let url = root.appendingPathComponent(file.path)
            if parts.count > 1 {
                for length in 1..<parts.count {
                    let relative = parts.prefix(length).joined(separator: "/")
                    if directories.insert(relative).inserted {
                        try requireDirectoryChain(root.appendingPathComponent(relative, isDirectory: true))
                    }
                }
            }
            try requireRegularFile(url)
            let data = try Data(contentsOf: url)
            guard data.count == file.bytes, NativeEvidenceDigest.bytes(data) == file.sha256 else {
                throw ContractError.invalid("W23 original asset bytes differ: " + file.path)
            }
        }
        paths.insert("asset-manifest.json")
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey]) else {
            throw ContractError.invalid("Cannot enumerate W23 asset closure")
        }
        var actual = Set<String>()
        for case let url as URL in e {
            let prefix = root.standardizedFileURL.path + "/", path = url.standardizedFileURL.path
            guard path.hasPrefix(prefix) else { throw ContractError.invalid("W23 asset leaves its closure") }
            let relative = String(path.dropFirst(prefix.count))
            let type = try FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType
            if type == .typeDirectory {
                guard directories.contains(relative) else { throw ContractError.invalid("Unexpected W23 asset directory") }
                continue
            }
            guard type == .typeRegular else { throw ContractError.invalid("Indirect W23 asset closure member") }
            actual.insert(relative)
        }
        guard actual == paths else { throw ContractError.invalid("W23 asset closure contains missing/extra files") }
        return try .init(root: root)
    }
}

package struct W23ReferenceBootstrapReceipt: Codable, Equatable, Sendable {
    package let identity: W23ReferenceRequestIdentity
    package let assets: W23ReferenceAssetVerification
    package let bootstrapProtocol, loadedVersion: String
    package let fontFaceCount: Int
    package let fontsReady, CSSReady: Bool
    package init(identity: W23ReferenceRequestIdentity, assets: W23ReferenceAssetVerification,
                bootstrapProtocol: String, loadedVersion: String, fontFaceCount: Int, fontsReady: Bool, CSSReady: Bool) throws {
        guard bootstrapProtocol == W23ReferenceContext.bootstrapProtocol,
              loadedVersion == identity.referenceContext.katexVersion,
              assets.manifestSHA256 == identity.referenceContext.assetManifestSHA256,
              fontFaceCount == 20, fontsReady, CSSReady else {
            throw ContractError.invalid("W23 bootstrap did not acknowledge exact current assets/fonts/context")
        }
        self.identity = identity; self.assets = assets; self.bootstrapProtocol = bootstrapProtocol
        self.loadedVersion = loadedVersion; self.fontFaceCount = fontFaceCount
        self.fontsReady = fontsReady; self.CSSReady = CSSReady
    }
    package func validateCurrent(_ current: W23ReferenceRequestIdentity) throws {
        guard identity == current else { throw ContractError.invalid("Stale W23 bootstrap source/token/epoch/backend") }
    }
    private enum CodingKeys: String, CodingKey { case identity, assets, bootstrapProtocol, loadedVersion, fontFaceCount, fontsReady, CSSReady }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(identity: c.decode(W23ReferenceRequestIdentity.self, forKey: .identity),
            assets: c.decode(W23ReferenceAssetVerification.self, forKey: .assets),
            bootstrapProtocol: c.decode(String.self, forKey: .bootstrapProtocol), loadedVersion: c.decode(String.self, forKey: .loadedVersion),
            fontFaceCount: c.decode(Int.self, forKey: .fontFaceCount), fontsReady: c.decode(Bool.self, forKey: .fontsReady),
            CSSReady: c.decode(Bool.self, forKey: .CSSReady))
    }
}

/// Terminal reference observation only. Accepted does not mean native available,
/// source parity, optical comparison or quality passed. Unknown warnings and
/// placeholder observation stay nil rather than being fabricated as absent.
package struct W23ReferencePublication: Codable, Equatable, Sendable {
    package let identity: W23ReferenceRequestIdentity
    package let bootstrap: W23ReferenceBootstrapReceipt
    package let result: ReferenceResult
    package let warningMessages: [String]?
    package let unsupportedPlaceholderObserved: Bool?
    package init(identity: W23ReferenceRequestIdentity, bootstrap: W23ReferenceBootstrapReceipt,
                result: ReferenceResult, warningMessages: [String]? = nil,
                unsupportedPlaceholderObserved: Bool? = nil) throws {
        try bootstrap.validateCurrent(identity)
        guard result.state != .pending else { throw ContractError.invalid("Pending W23 reference is not a terminal publication") }
        if result.state == .accepted || result.state == .rejected {
            guard result.version == identity.referenceContext.katexVersion, result.fontsReady else {
                throw ContractError.invalid("Successful W23 reference terminal requires its actual loaded version/fonts")
            }
        }
        self.identity = identity; self.bootstrap = bootstrap; self.result = result
        self.warningMessages = warningMessages; self.unsupportedPlaceholderObserved = unsupportedPlaceholderObserved
    }
    package func validateCurrent(_ current: W23ReferenceRequestIdentity) throws {
        guard identity == current else { throw ContractError.invalid("Stale W23 reference publication") }
        try bootstrap.validateCurrent(current)
    }
    private enum CodingKeys: String, CodingKey { case identity, bootstrap, result, warningMessages, unsupportedPlaceholderObserved }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(identity: c.decode(W23ReferenceRequestIdentity.self, forKey: .identity),
            bootstrap: c.decode(W23ReferenceBootstrapReceipt.self, forKey: .bootstrap),
            result: c.decode(ReferenceResult.self, forKey: .result),
            warningMessages: c.decodeIfPresent([String].self, forKey: .warningMessages),
            unsupportedPlaceholderObserved: c.decodeIfPresent(Bool.self, forKey: .unsupportedPlaceholderObserved))
    }
}
