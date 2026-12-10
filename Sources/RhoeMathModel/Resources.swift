import Foundation

public struct FontID: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}
public struct GlyphID: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }
}

public struct VariationCoordinate: Codable, Hashable, Sendable {
    public let axis: String
    public let value: Double
    public init(axis: String, value: Double) throws {
        guard axis.utf8.count == 4, axis.utf8.allSatisfy({ (32...126).contains($0) }), value.isFinite else {
            throw ContractError.invalid("Invalid OpenType variation coordinate")
        }
        self.axis = axis; self.value = value
    }
    private enum CodingKeys: String, CodingKey { case axis, value }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(axis: c.decode(String.self, forKey: .axis), value: c.decode(Double.self, forKey: .value))
    }
}

public struct FontFeatureSetting: Codable, Hashable, Sendable {
    public let tag: String
    public let value: UInt32
    public init(tag: String, value: UInt32) throws {
        guard tag.utf8.count == 4, tag.utf8.allSatisfy({ (32...126).contains($0) }) else {
            throw ContractError.invalid("Invalid OpenType feature tag")
        }
        self.tag = tag; self.value = value
    }
    private enum CodingKeys: String, CodingKey { case tag, value }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(tag: c.decode(String.self, forKey: .tag), value: c.decode(UInt32.self, forKey: .value))
    }
}

/// Provider-independent identity; no URL lookup, font fallback, native handle or alias resolver.
public struct FontResource: Codable, Hashable, Sendable {
    public let id: FontID
    public let binarySHA256: SHA256Digest
    public let faceIndex: UInt32
    public let postScriptName: String
    public let glyphCount: UInt32
    public let unitsPerEm: UInt16
    public let variations: [VariationCoordinate]
    public let features: [FontFeatureSetting]
    public init(id: FontID, binarySHA256: SHA256Digest, faceIndex: UInt32, postScriptName: String,
                glyphCount: UInt32, unitsPerEm: UInt16, variations: [VariationCoordinate] = [],
                features: [FontFeatureSetting] = []) throws {
        guard !id.rawValue.isEmpty, !postScriptName.isEmpty, (1...65_536).contains(glyphCount),
              (16...16_384).contains(unitsPerEm),
              Set(variations.map(\.axis)).count == variations.count,
              Set(features.map(\.tag)).count == features.count else {
            throw ContractError.invalid("Invalid font identity or duplicate variation/feature")
        }
        self.id = id; self.binarySHA256 = binarySHA256; self.faceIndex = faceIndex
        self.postScriptName = postScriptName; self.glyphCount = glyphCount; self.unitsPerEm = unitsPerEm
        self.variations = variations.sorted { $0.axis < $1.axis }
        self.features = features.sorted { $0.tag < $1.tag }
    }
    private enum CodingKeys: String, CodingKey {
        case id, binarySHA256, faceIndex, postScriptName, glyphCount, unitsPerEm, variations, features
    }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(id: c.decode(FontID.self, forKey: .id), binarySHA256: c.decode(SHA256Digest.self, forKey: .binarySHA256),
                      faceIndex: c.decode(UInt32.self, forKey: .faceIndex), postScriptName: c.decode(String.self, forKey: .postScriptName),
                      glyphCount: c.decode(UInt32.self, forKey: .glyphCount), unitsPerEm: c.decode(UInt16.self, forKey: .unitsPerEm),
                      variations: c.decode([VariationCoordinate].self, forKey: .variations),
                      features: c.decode([FontFeatureSetting].self, forKey: .features))
    }
}

/// Selection receipt for the real RhoeFontRuntime catalog API; filePosition is not a collection face index.
public struct TypographySelection: Codable, Hashable, Sendable {
    public let package: String
    public let sourceRevision: String
    public let catalogPath: String
    public let catalogSHA256: SHA256Digest
    public let distributionAnchor: String
    public let familyID: String
    public let alias: String
    public let filePosition: Int
    public init(package: String, sourceRevision: String, catalogPath: String, catalogSHA256: SHA256Digest,
                distributionAnchor: String, familyID: String, alias: String, filePosition: Int) throws {
        guard [package, sourceRevision, catalogPath, distributionAnchor, familyID, alias].allSatisfy({ !$0.isEmpty }),
              filePosition > 0 else { throw ContractError.invalid("Incomplete typography selection provenance") }
        self.package = package; self.sourceRevision = sourceRevision; self.catalogPath = catalogPath
        self.catalogSHA256 = catalogSHA256; self.distributionAnchor = distributionAnchor
        self.familyID = familyID; self.alias = alias; self.filePosition = filePosition
    }
    private enum CodingKeys: String, CodingKey {
        case package, sourceRevision, catalogPath, catalogSHA256, distributionAnchor, familyID, alias, filePosition
    }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(package: c.decode(String.self, forKey: .package), sourceRevision: c.decode(String.self, forKey: .sourceRevision),
                      catalogPath: c.decode(String.self, forKey: .catalogPath), catalogSHA256: c.decode(SHA256Digest.self, forKey: .catalogSHA256),
                      distributionAnchor: c.decode(String.self, forKey: .distributionAnchor), familyID: c.decode(String.self, forKey: .familyID),
                      alias: c.decode(String.self, forKey: .alias), filePosition: c.decode(Int.self, forKey: .filePosition))
    }
}

public enum ResourceResolution: Codable, Hashable, Sendable {
    /// Exact one-face production OpenType selection. Not compatibility/test resources.
    case openTypeMath(OpenTypeMathResourceIdentity)
    /// Separately selected exact W24 math face and the four pinned STIX text faces.
    case openTypeMathText(OpenTypeMathResourceIdentity)
    /// Explicit W26 math and pinned STIX text faces for shared authenticated source.
    case openTypeSharedMathText(OpenTypeMathResourceIdentity)
    /// W26 math and STIX text with the three exact selected KaTeX digit faces.
    case openTypeSharedMathTextStyledDigits(OpenTypeMathResourceIdentity)
    /// V15 shared text with explicit pinned KaTeX sans/typewriter faces.
    case openTypeSharedTextFamilies(OpenTypeMathResourceIdentity, styledDigits: Bool)
    case typographyAdapter(TypographySelection)
    /// Production compatibility resources, separate from the semantic typography alias catalogue.
    case katexCompatibility(commit: String, inventorySHA256: SHA256Digest)
    /// Test-only exact assets. This does not claim integration with the typography resolver.
    case pinnedContractFixture(id: String, pinSHA256: SHA256Digest)
}

public enum FontClosureStage: String, Codable, Hashable, Sendable { case declared, provisioned, observed, packaged }

public struct FontClosure: Codable, Hashable, Sendable {
    public let resolution: ResourceResolution
    public let fonts: [FontResource]
    public let stage: FontClosureStage
    public init(resolution: ResourceResolution, fonts: [FontResource], stage: FontClosureStage = .declared) throws {
        switch resolution {
        case .openTypeMath(let identity):
            guard fonts == [identity.font] else {
                throw ContractError.invalid("Mixed or substituted OpenType font closure")
            }
        case .openTypeMathText(let identity):
            let expected = try [identity.font] + OpenTypeTextFace.stixFaces.map { try $0.resource() }
            guard identity == (try OpenTypeMathResourceIdentity.stixW24()),
                  fonts.sorted(by: { $0.id.rawValue < $1.id.rawValue }) == expected.sorted(by: { $0.id.rawValue < $1.id.rawValue }) else {
                throw ContractError.invalid("Unselected STIX math/text closure")
            }
        case .openTypeSharedMathText(let identity):
            let expected = try [identity.font] + OpenTypeTextFace.stixFaces.map { try $0.resource() }
            guard (identity == (try OpenTypeW26DotlessContract.resources) || identity.isCustom),
                  fonts.sorted(by: { $0.id.rawValue < $1.id.rawValue }) == expected.sorted(by: { $0.id.rawValue < $1.id.rawValue }) else {
                throw ContractError.invalid("Unselected shared math/text closure")
            }
        case .openTypeSharedMathTextStyledDigits(let identity):
            let expected = try [identity.font] + OpenTypeTextFace.stixFaces.map { try $0.resource() } + StyledDigitContract.resources()
            guard identity == (try OpenTypeW26DotlessContract.resources),
                  fonts.sorted(by: { $0.id.rawValue < $1.id.rawValue }) == expected.sorted(by: { $0.id.rawValue < $1.id.rawValue }) else {
                throw ContractError.invalid("Unselected shared math/text/styled-digit closure")
            }
        case .openTypeSharedTextFamilies(let identity, let styledDigits):
            let expected = try [identity.font] + OpenTypeTextFace.sharedFaces.map { try $0.resource() } + (styledDigits ? StyledDigitContract.resources() : [])
            guard identity == (try OpenTypeW26DotlessContract.resources), Set(fonts) == Set(expected),
                  fonts.count == Set(expected).count else { throw ContractError.invalid("Unselected shared text-family closure") }
        case .typographyAdapter: break
        case .katexCompatibility(let commit, _):
            guard commit == EngineContract.katexCommit else {
                throw ContractError.invalid("Unadmitted compatibility resource commit")
            }
        case .pinnedContractFixture(let id, _):
            guard !id.isEmpty else { throw ContractError.invalid("Empty resource fixture identity") }
        }
        guard !fonts.isEmpty, Set(fonts.map(\.id)).count == fonts.count else {
            throw ContractError.invalid("Empty or duplicate font closure")
        }
        self.resolution = resolution; self.fonts = fonts.sorted { $0.id.rawValue < $1.id.rawValue }
        self.stage = stage
    }
    private enum CodingKeys: String, CodingKey { case resolution, fonts, stage }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(resolution: c.decode(ResourceResolution.self, forKey: .resolution),
                      fonts: c.decode([FontResource].self, forKey: .fonts),
                      stage: c.decode(FontClosureStage.self, forKey: .stage))
    }
}

public enum OverflowPolicy: Codable, Hashable, Sendable {
    case unbounded
    case inspectableViewport(width: DrawingPoints)
    public func validate() throws {
        if case .inspectableViewport(let width) = self, width.value <= 0 {
            throw ContractError.invalid("Viewport width must be positive")
        }
    }
}

public struct LayoutRequest: Codable, Hashable, Sendable {
    public let notation: ValidatedNotationDocument
    public let profile: LayoutProfile
    public let nominalSize: DrawingPoints
    public let resources: FontClosure
    public let overflow: OverflowPolicy
    /// Width of a top-level display equation, excluding output padding.
    public let equationWidth: DrawingPoints?
    public init(notation: ValidatedNotationDocument, profile: LayoutProfile, nominalSize: DrawingPoints,
                resources: FontClosure, overflow: OverflowPolicy = .unbounded, equationWidth: DrawingPoints? = nil) throws {
        guard nominalSize.value > 0 else { throw ContractError.invalid("Nominal size must be positive") }
        try overflow.validate()
        if let equationWidth {
            guard equationWidth.value > 0, equationWidth.value <= 65_536,
                  notation.draft.mode == .display,
                  profile == .rhoeTeXMacroSharedV15 || profile == .openTypeMacroSharedV15 else {
                throw ContractError.invalid("Equation width requires a positive bounded current display layout")
            }
        }
        self.notation = notation; self.profile = profile; self.nominalSize = nominalSize
        self.resources = resources; self.overflow = overflow; self.equationWidth = equationWidth
    }
    private enum CodingKeys: String, CodingKey { case notation, profile, nominalSize, resources, overflow, equationWidth }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(notation: c.decode(ValidatedNotationDocument.self, forKey: .notation),
                      profile: c.decode(LayoutProfile.self, forKey: .profile),
                      nominalSize: c.decode(DrawingPoints.self, forKey: .nominalSize),
                      resources: c.decode(FontClosure.self, forKey: .resources),
                      overflow: c.decode(OverflowPolicy.self, forKey: .overflow),
                      equationWidth: c.decodeIfPresent(DrawingPoints.self, forKey: .equationWidth))
    }
}
