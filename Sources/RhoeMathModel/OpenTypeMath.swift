import Foundation

/// Percentage values never enter design-unit conversion. Script levels apply
/// their own percentage to nominal text size, rather than multiplying levels.
public struct MathPercentage: Codable, Hashable, Sendable {
    public let value: UInt16
    public init(_ value: UInt16) throws {
        guard value <= 100 else { throw ContractError.invalid("Invalid finite MATH percentage") }
        self.value = value
    }
    public init(from decoder: any Decoder) throws { try self.init(decoder.singleValueContainer().decode(UInt16.self)) }
    public func encode(to encoder: any Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(value) }
    public func applying(toNominal size: DrawingPoints) throws -> DrawingPoints {
        guard size.value > 0, value > 0 else { throw ContractError.invalid("Nonpositive script size") }
        return try DrawingPoints(size.value * Double(value) / 100)
    }
}

public enum OpenTypeMathContract {
    public static let resourceRevision = "E17.STIXTwoMath.resource.v1"
    public static let decoderRevision = "W17.C.opentype-decoder.v1"
    public static let metricsRevision = "W17.C.opentype-metrics.v1"
    public static let layoutPolicy = "W17.C.opentype-scripts.v1"
    public static let devicePolicy = "W17.design-units-no-device.v1"
    public static let projectionProducer = "W17.B.OpenType.semantic.v1"
    public static let fractionProjectionProducer = "W18.B.OpenType.fractions.v1"
    public static let correctedMetricsRevision = "W18.C.opentype-metrics.root-axis.v2"
    public static let correctedScriptPolicy = "W18.C.opentype-scripts.root-axis.v2"
    public static let fractionPolicy = "W18.C.opentype-fractions.v1"
    /// Finite structural capability, separate from unchanged font/map identities.
    public static func projectionProducer(for profile: LayoutProfile) throws -> String {
        switch profile {
        case .openTypeO1, .openTypeO1V2: projectionProducer
        case .openTypeO2: fractionProjectionProducer
        case .openTypeO3: "W19.B.OpenType.delimiters.v1"
        case .openTypeW23: W23Contract.openTypeProjectionProducer
        case .openTypeW24: W24Contract.openTypeProjectionProducer
        case .openTypeMacroSymbolsV1: "RC1.S2.B.opentype.macro.symbols.v1"
        case .openTypeMacroScriptsV1: "RC1.S2.B.opentype.macro.symbols-scripts.v1"
        case .openTypeMacroStructuresV1: "RC1.S2.B.opentype.macro.structures.v1"
        case .openTypeMacroStructuresV2: "RC1.S2.B.opentype.macro.structures.v2"
        case .openTypeMacroDefinitionsV1: "RC1.S2.B.opentype.macro.definitions.v1"
        case .openTypeMacroDefinitionsV2: "RC1.S2.B.opentype.macro.definitions.v2"
        case .openTypeMacroBuiltinsV1: "RC1.S2.B.opentype.macro.builtins.v1"
        case .openTypeMacroSharedV1: "RC1.S2.B.opentype.macro.shared.v1"
        case .openTypeMacroSharedV2: "RC1.S2.B.opentype.macro.shared.v2"
        case .openTypeMacroSharedV9: "RC1.S2.B.opentype.macro.shared.v9"
        case .openTypeMacroSharedV10: "RC1.S2.B.opentype.macro.shared.v10"
        case .openTypeMacroSharedV15: "RC1.S2.B.opentype.macro.shared.v15"; case .openTypeMacroSharedV14: "RC1.S2.B.opentype.macro.shared.v14"; case .openTypeMacroSharedV13: "RC1.S2.B.opentype.macro.shared.v13"; case .openTypeMacroSharedV12: "RC1.S2.B.opentype.macro.shared.v12"
        case .openTypeMacroSharedV11: "RC1.S2.B.opentype.macro.shared.v11"
        case .openTypeMacroSharedV8: "RC1.S2.B.opentype.macro.shared.v8"
        case .openTypeMacroSharedV7: "RC1.S2.B.opentype.macro.shared.v7"
        case .openTypeMacroSharedV6: "RC1.S2.B.opentype.macro.shared.v6"
        case .openTypeMacroSharedV5: "RC1.S2.B.opentype.macro.shared.v5"
        case .openTypeMacroSharedV4: "RC1.S2.B.opentype.macro.shared.v4"
        case .openTypeMacroSharedV3: "RC1.S2.B.opentype.macro.shared.v3"
        case .openTypeW25: OpenTypeW25Contract.projectionProducer
        case .openTypeW25V2: OpenTypeW26Contract.projectionProducer
        case .openTypeW25V3: OpenTypeW26AccentContract.projectionProducer
        case .openTypeW25V4: OpenTypeW26DecorationContract.projectionProducer
        case .openTypeW25V5, .openTypeRC1BraceLabelsV1: OpenTypeW26DotlessContract.projectionProducer
        default: throw ContractError.invalid("Unadmitted OpenType projection profile")
        }
    }
    public static func metricsRevision(for profile: LayoutProfile) throws -> String {
        switch profile {
        case .openTypeO1: metricsRevision
        case .openTypeO1V2, .openTypeO2: correctedMetricsRevision
        case .openTypeO3: "W19.C.opentype-metrics.delimiters.v1"
        case .openTypeW23: OpenTypeW23Contract.metricsRevision
        case .openTypeW24: OpenTypeW24Contract.metricsRevision
        case .openTypeMacroSymbolsV1: "RC1.S2.C.opentype-metrics.macro.symbols.v1"
        case .openTypeMacroScriptsV1: "RC1.S2.C.opentype-metrics.macro.symbols-scripts.v1"
        case .openTypeMacroStructuresV1: "RC1.S2.C.opentype-metrics.macro.structures.v1"
        case .openTypeMacroStructuresV2: "RC1.S2.C.opentype-metrics.macro.structures.v2"
        case .openTypeMacroDefinitionsV1: "RC1.S2.C.opentype-metrics.macro.definitions.v1"
        case .openTypeMacroDefinitionsV2: "RC1.S2.C.opentype-metrics.macro.definitions.v2"
        case .openTypeMacroBuiltinsV1: "RC1.S2.C.opentype-metrics.macro.builtins.v1"
        case .openTypeW25: OpenTypeW25Contract.metricsRevision
        case .openTypeW25V2: OpenTypeW26Contract.metricsRevision
        case .openTypeW25V3: OpenTypeW26AccentContract.metricsRevision
        case .openTypeW25V4: OpenTypeW26DecorationContract.metricsRevision
        case .openTypeW25V5, .openTypeRC1BraceLabelsV1, .openTypeMacroSharedV1, .openTypeMacroSharedV2, .openTypeMacroSharedV3, .openTypeMacroSharedV4, .openTypeMacroSharedV5, .openTypeMacroSharedV6, .openTypeMacroSharedV7, .openTypeMacroSharedV8, .openTypeMacroSharedV9, .openTypeMacroSharedV10, .openTypeMacroSharedV11, .openTypeMacroSharedV12, .openTypeMacroSharedV13, .openTypeMacroSharedV15, .openTypeMacroSharedV14: OpenTypeW26DotlessContract.metricsRevision
        default: throw ContractError.invalid("Unadmitted OpenType metrics profile")
        }
    }
    public static func layoutPolicy(for profile: LayoutProfile) throws -> String {
        switch profile {
        case .openTypeO1: layoutPolicy
        case .openTypeO1V2: correctedScriptPolicy
        case .openTypeO2: fractionPolicy
        case .openTypeO3: "W19.C.opentype-delimiters.v1"
        case .openTypeW23: OpenTypeW23Contract.layoutPolicy
        case .openTypeW24: OpenTypeW24Contract.layoutPolicy
        case .openTypeMacroSymbolsV1: "RC1.S2.C.opentype-policy.macro.symbols.v1"
        case .openTypeMacroScriptsV1: "RC1.S2.C.opentype-policy.macro.symbols-scripts.v1"
        case .openTypeMacroStructuresV1: "RC1.S2.C.opentype-policy.macro.structures.v1"
        case .openTypeMacroStructuresV2: "RC1.S2.C.opentype-policy.macro.structures.v2"
        case .openTypeMacroDefinitionsV1: "RC1.S2.C.opentype-policy.macro.definitions.v1"
        case .openTypeMacroDefinitionsV2: "RC1.S2.C.opentype-policy.macro.definitions.v2"
        case .openTypeMacroBuiltinsV1: "RC1.S2.C.opentype-policy.macro.builtins.v1"
        case .openTypeW25: OpenTypeW25Contract.layoutPolicy
        case .openTypeW25V2: OpenTypeW26Contract.layoutPolicy
        case .openTypeW25V3: OpenTypeW26AccentContract.layoutPolicy
        case .openTypeW25V4: OpenTypeW26DecorationContract.layoutPolicy
        case .openTypeW25V5: OpenTypeW26DotlessContract.layoutPolicy
        case .openTypeRC1BraceLabelsV1: "RC1.C.opentype.brace-labels.v1"
        case .openTypeMacroSharedV1: "RC1.S2.C.opentype.macro.shared.v1"
        case .openTypeMacroSharedV2: "RC1.S2.C.opentype.macro.shared.v2"
        case .openTypeMacroSharedV9: "RC1.S2.C.opentype.macro.shared.v9"
        case .openTypeMacroSharedV10: "RC1.S2.C.opentype.macro.shared.v10"
        case .openTypeMacroSharedV15: "RC1.S2.C.opentype.macro.shared.v15"; case .openTypeMacroSharedV14: "RC1.S2.C.opentype.macro.shared.v14"; case .openTypeMacroSharedV13: "RC1.S2.C.opentype.macro.shared.v13"; case .openTypeMacroSharedV12: "RC1.S2.C.opentype.macro.shared.v12"
        case .openTypeMacroSharedV11: "RC1.S2.C.opentype.macro.shared.v11"
        case .openTypeMacroSharedV8: "RC1.S2.C.opentype.macro.shared.v8"
        case .openTypeMacroSharedV7: "RC1.S2.C.opentype.macro.shared.v7"
        case .openTypeMacroSharedV6: "RC1.S2.C.opentype.macro.shared.v6"
        case .openTypeMacroSharedV5: "RC1.S2.C.opentype.macro.shared.v5"
        case .openTypeMacroSharedV4: "RC1.S2.C.opentype.macro.shared.v4"
        case .openTypeMacroSharedV3: "RC1.S2.C.opentype.macro.shared.v3"
        default: throw ContractError.invalid("Unadmitted OpenType layout profile")
        }
    }
    public static let fontSHA256 = "3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c"
    public static let mathSHA256 = "0af4bf095e9d3a968b460b83d589b5c0a6dc58762fe1f3cb3dece03fd5344c4a"
    public static let manifestSHA256 = "62ff1a3f63b196ee0b2e55e75aab86a4120325170e85f044c4ac713d058630b8"
    public static var semanticMapIdentity: RegistryIdentity {
        get throws { try RegistryIdentity(revision: "W17.O1.semantic69.v1", digest: SHA256Digest("4d0d9e0c35b6fe832a61bfc0bfe7f553b288c587a11fb0934c322ac435aaf6a2")) }
    }
    public static let delimiterResourceRevision = "E19.STIXTwoMath.delimiters.v1"
    public static let delimiterManifestSHA256 = "b74f08771ce40c7dabaf424043dfefb5f6e36066e20f7d2c80d5297d6a1f522b"
    public static var delimiterSemanticMapIdentity: RegistryIdentity {
        get throws { try RegistryIdentity(revision: "W19.O3.semantic83.v1", digest: SHA256Digest("a08193e55eb5b1f89477278f459b0374d5ab1825e9ef139c3135444aa399921a")) }
    }
    public static func semanticMapIdentity(for profile: LayoutProfile) throws -> RegistryIdentity {
        _ = try projectionProducer(for: profile)
        if profile == .openTypeW23 { return try OpenTypeW23Contract.logicalMapIdentity }
        if profile == .openTypeW24 || profile == .openTypeMacroSymbolsV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroStructuresV1 || (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1))) { return try OpenTypeW24Contract.logicalMapIdentity }
        if profile == .openTypeW25 { return try OpenTypeW25Contract.logicalMapIdentity }
        if profile == .openTypeW25V2 { return try OpenTypeW26Contract.logicalMapIdentity }
        if profile == .openTypeW25V3 { return try OpenTypeW26AccentContract.logicalMapIdentity }
        if profile == .openTypeW25V4 { return try OpenTypeW26DecorationContract.logicalMapIdentity }
        if profile == .openTypeW25V5 || profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))) { return try OpenTypeW26DotlessContract.logicalMapIdentity }
        return try profile == .openTypeO3 ? delimiterSemanticMapIdentity : semanticMapIdentity
    }
    /// Logical delimiter meanings stay separate from physical construction lookup.
    public static let delimiterSemanticScalars: Set<UInt32> = [40, 41, 91, 93, 123, 125, 8739, 8741, 8968, 8969, 8970, 8971, 10216, 10217]
    public static func delimiterConstructionScalar(for logicalScalar: UInt32) throws -> UInt32 {
        guard delimiterSemanticScalars.contains(logicalScalar) else { throw ContractError.invalid("Unselected O3 delimiter meaning") }
        switch logicalScalar {
        case 0x2223: return 0x007C
        case 0x2225: return 0x2016
        default: return logicalScalar
        }
    }
    public static var sourceRegistry: RegistryIdentity {
        get throws { try RegistryIdentity(revision: "E16.features-primary-dotless.v1", digest: SHA256Digest("cebd4fe1d6a8631ac0daa31597683a6358f765cf4f0a4e0d98d24bb7ef0e19f2")) }
    }
    public static func stixFont() throws -> FontResource {
        try FontResource(id: FontID(rawValue: "stix-two-math/2.13b171/regular"), binarySHA256: SHA256Digest(fontSHA256),
            faceIndex: 0, postScriptName: "STIXTwoMath-Regular", glyphCount: 6760, unitsPerEm: 1000)
    }
    /// Exactly the reviewed finite semantic scalar set. Variant is intent
    /// metadata; these already styled Unicode scalars are not styled twice.
    public static let semanticScalars: Set<UInt32> = {
        var values = Set<UInt32>(0x1D434...0x1D44D)
        values.formUnion(0x1D44E...0x1D467); values.remove(0x1D455); values.insert(0x210E)
        values.formUnion(0x30...0x39); values.formUnion([0x2B, 0x2212, 0x3D, 0x1D6FC, 0x1D6FD, 0x1D6FE, 0x1D703])
        return values
    }()
    public static func points(_ length: FontDesignUnits, pointSize: DrawingPoints, unitsPerEm: UInt16) throws -> DrawingPoints {
        guard pointSize.value > 0, (16...16_384).contains(unitsPerEm) else { throw ContractError.invalid("Invalid MATH scale") }
        return try DrawingPoints(length.value * pointSize.value / Double(unitsPerEm))
    }
}

/// A production selection descriptor, not a trusted font-data snapshot. C must
/// derive trusted tables/handles from these exact bytes and verify the envelope.
public struct OpenTypeMathResourceIdentity: Codable, Hashable, Sendable {
    public let revision: String
    public let font: FontResource
    public let mathSHA256: SHA256Digest
    public let manifestSHA256: SHA256Digest
    public let decoderRevision: String
    public let devicePolicy: String
    public let semanticMap: RegistryIdentity
    public init(revision: String, font: FontResource, mathSHA256: SHA256Digest, manifestSHA256: SHA256Digest,
                decoderRevision: String, devicePolicy: String, semanticMap: RegistryIdentity) throws {
        let oldMap = try OpenTypeMathContract.semanticMapIdentity
        let delimiterMap = try OpenTypeMathContract.delimiterSemanticMapIdentity
        let oldSelection = revision == OpenTypeMathContract.resourceRevision
            && manifestSHA256.hex == OpenTypeMathContract.manifestSHA256
            && semanticMap == oldMap
        let delimiterSelection = revision == OpenTypeMathContract.delimiterResourceRevision
            && manifestSHA256.hex == OpenTypeMathContract.delimiterManifestSHA256
            && semanticMap == delimiterMap
        let w23Map = try OpenTypeW23Contract.logicalMapIdentity
        let w23Selection = revision == OpenTypeW23Contract.resourceRevision
            && manifestSHA256.hex == OpenTypeW23Contract.manifestSHA256
            && semanticMap == w23Map
        let w24Map = try OpenTypeW24Contract.logicalMapIdentity
        let w24Selection = revision == OpenTypeW24Contract.resourceRevision
            && manifestSHA256.hex == OpenTypeW24Contract.manifestSHA256
            && semanticMap == w24Map
        let w25Map = try OpenTypeW25Contract.logicalMapIdentity
        let w25Selection = revision == OpenTypeW25Contract.resourceRevision
            && manifestSHA256.hex == OpenTypeW25Contract.manifestSHA256
            && semanticMap == w25Map
        let accentSelection = revision == OpenTypeW26AccentContract.resourceRevision
            && manifestSHA256.hex == OpenTypeW26AccentContract.manifestSHA256
            && semanticMap == w25Map
        let decorationSelection = revision == OpenTypeW26DecorationContract.resourceRevision
            && manifestSHA256.hex == OpenTypeW26DecorationContract.manifestSHA256
            && semanticMap == w25Map
        let dotlessMap = try OpenTypeW26DotlessContract.logicalMapIdentity
        let dotlessSelection = revision == OpenTypeW26DotlessContract.resourceRevision
            && manifestSHA256.hex == OpenTypeW26DotlessContract.manifestSHA256
            && semanticMap == dotlessMap
        let customSelection = revision == Self.customRevision && semanticMap == dotlessMap
            && manifestSHA256.hex == Self.customManifestSHA256 && font.faceIndex == 0
            && font.variations.isEmpty && font.features.isEmpty
            && font.id.rawValue == "custom-math/sha256/" + font.binarySHA256.hex
        let pinnedFont = try OpenTypeMathContract.stixFont()
        let pinnedSelection = (oldSelection || delimiterSelection || w23Selection || w24Selection || w25Selection || accentSelection || decorationSelection || dotlessSelection)
            && font == pinnedFont && mathSHA256.hex == OpenTypeMathContract.mathSHA256
        guard (pinnedSelection || customSelection), decoderRevision == OpenTypeMathContract.decoderRevision,
              devicePolicy == OpenTypeMathContract.devicePolicy else {
            throw ContractError.invalid("Unadmitted OpenType resource selection")
        }
        self.revision = revision; self.font = font; self.mathSHA256 = mathSHA256; self.manifestSHA256 = manifestSHA256
        self.decoderRevision = decoderRevision; self.devicePolicy = devicePolicy; self.semanticMap = semanticMap
    }
    /// Separate identity for an explicitly supplied standalone static face.
    package static let customRevision = "SM07.5.custom-math-resource.v1"
    package static let customManifest = "SM07.5 custom OpenType MATH resource contract v1; static face 0; SHA-256 font and MATH; W26 semantic map; design units"
    package static let customManifestSHA256 = "2c88cee916ef3a9399a58ec96f50bce9a97af0fab02c2f76c23f2bc5444f81fd"
    package var isCustom: Bool { revision == Self.customRevision }
    package static func custom(font: FontResource, mathSHA256: SHA256Digest) throws -> Self {
        try Self(revision: customRevision, font: font, mathSHA256: mathSHA256,
            manifestSHA256: SHA256Digest(customManifestSHA256), decoderRevision: OpenTypeMathContract.decoderRevision,
            devicePolicy: OpenTypeMathContract.devicePolicy, semanticMap: OpenTypeW26DotlessContract.logicalMapIdentity)
    }

    public static func stixO1() throws -> Self {
        try Self(revision: OpenTypeMathContract.resourceRevision, font: OpenTypeMathContract.stixFont(),
            mathSHA256: SHA256Digest(OpenTypeMathContract.mathSHA256), manifestSHA256: SHA256Digest(OpenTypeMathContract.manifestSHA256),
            decoderRevision: OpenTypeMathContract.decoderRevision, devicePolicy: OpenTypeMathContract.devicePolicy,
            semanticMap: OpenTypeMathContract.semanticMapIdentity)
    }
    public static func stixO3() throws -> Self {
        try Self(revision: OpenTypeMathContract.delimiterResourceRevision, font: OpenTypeMathContract.stixFont(),
            mathSHA256: SHA256Digest(OpenTypeMathContract.mathSHA256), manifestSHA256: SHA256Digest(OpenTypeMathContract.delimiterManifestSHA256),
            decoderRevision: OpenTypeMathContract.decoderRevision, devicePolicy: OpenTypeMathContract.devicePolicy,
            semanticMap: OpenTypeMathContract.delimiterSemanticMapIdentity)
    }
    public static func stixW23() throws -> Self {
        try Self(revision: OpenTypeW23Contract.resourceRevision, font: OpenTypeMathContract.stixFont(),
            mathSHA256: SHA256Digest(OpenTypeMathContract.mathSHA256), manifestSHA256: SHA256Digest(OpenTypeW23Contract.manifestSHA256),
            decoderRevision: OpenTypeMathContract.decoderRevision, devicePolicy: OpenTypeMathContract.devicePolicy,
            semanticMap: OpenTypeW23Contract.logicalMapIdentity)
    }
    public static func stixW24() throws -> Self {
        try Self(revision:OpenTypeW24Contract.resourceRevision,font:OpenTypeMathContract.stixFont(),
            mathSHA256:SHA256Digest(OpenTypeMathContract.mathSHA256),manifestSHA256:SHA256Digest(OpenTypeW24Contract.manifestSHA256),
            decoderRevision:OpenTypeMathContract.decoderRevision,devicePolicy:OpenTypeMathContract.devicePolicy,
            semanticMap:OpenTypeW24Contract.logicalMapIdentity)
    }
    public static func stixW25() throws -> Self {
        try Self(revision:OpenTypeW25Contract.resourceRevision,font:OpenTypeMathContract.stixFont(),
            mathSHA256:SHA256Digest(OpenTypeMathContract.mathSHA256),manifestSHA256:SHA256Digest(OpenTypeW25Contract.manifestSHA256),
            decoderRevision:OpenTypeMathContract.decoderRevision,devicePolicy:OpenTypeMathContract.devicePolicy,
            semanticMap:OpenTypeW25Contract.logicalMapIdentity)
    }
    public static func stixW26Accents() throws -> Self {
        try Self(revision:OpenTypeW26AccentContract.resourceRevision,font:OpenTypeMathContract.stixFont(),
            mathSHA256:SHA256Digest(OpenTypeMathContract.mathSHA256),manifestSHA256:SHA256Digest(OpenTypeW26AccentContract.manifestSHA256),
            decoderRevision:OpenTypeMathContract.decoderRevision,devicePolicy:OpenTypeMathContract.devicePolicy,
            semanticMap:OpenTypeW26AccentContract.logicalMapIdentity)
    }
    public static func stixW26Decorations() throws -> Self {
        try Self(revision:OpenTypeW26DecorationContract.resourceRevision,font:OpenTypeMathContract.stixFont(),
            mathSHA256:SHA256Digest(OpenTypeMathContract.mathSHA256),manifestSHA256:SHA256Digest(OpenTypeW26DecorationContract.manifestSHA256),
            decoderRevision:OpenTypeMathContract.decoderRevision,devicePolicy:OpenTypeMathContract.devicePolicy,
            semanticMap:OpenTypeW26DecorationContract.logicalMapIdentity)
    }
    public static func stixW26Dotless() throws -> Self {
        try Self(revision:OpenTypeW26DotlessContract.resourceRevision,font:OpenTypeMathContract.stixFont(),
            mathSHA256:SHA256Digest(OpenTypeMathContract.mathSHA256),manifestSHA256:SHA256Digest(OpenTypeW26DotlessContract.manifestSHA256),
            decoderRevision:OpenTypeMathContract.decoderRevision,devicePolicy:OpenTypeMathContract.devicePolicy,
            semanticMap:OpenTypeW26DotlessContract.logicalMapIdentity)
    }
    private enum CodingKeys: String, CodingKey { case revision, font, mathSHA256, manifestSHA256, decoderRevision, devicePolicy, semanticMap }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(revision: c.decode(String.self, forKey: .revision), font: c.decode(FontResource.self, forKey: .font),
            mathSHA256: c.decode(SHA256Digest.self, forKey: .mathSHA256), manifestSHA256: c.decode(SHA256Digest.self, forKey: .manifestSHA256),
            decoderRevision: c.decode(String.self, forKey: .decoderRevision), devicePolicy: c.decode(String.self, forKey: .devicePolicy),
            semanticMap: c.decode(RegistryIdentity.self, forKey: .semanticMap))
    }
}

public struct OpenTypeSemanticAtom: Codable, Hashable, Sendable {
    public let nodeID: NodeID
    public let scalars: [UInt32]
    public let atomClass: AtomClass
    public let variant: MathVariant
    /// Nil retains the historical constructor and omitted wire field.
    public let selection: RegistryIdentity?
    public init(nodeID: NodeID, scalars: [UInt32], atomClass: AtomClass, variant: MathVariant,
                selection: RegistryIdentity? = nil) throws {
        guard !scalars.isEmpty, scalars.count <= 16_384 else { throw ContractError.invalid("Unknown/empty O1 semantic scalar payload") }
        if let selection, selection == (try OpenTypeW26DotlessContract.logicalMapIdentity) {
            guard scalars.allSatisfy({OpenTypeW26DotlessContract.logicalScalars.contains($0)}) else {
                throw ContractError.invalid("Unselected W26 dotless logical scalar payload")
            }
        } else if let selection, selection == (try OpenTypeW25Contract.logicalMapIdentity) {
            guard scalars.allSatisfy({OpenTypeW25Contract.logicalScalars.contains($0)}) else {
                throw ContractError.invalid("Unselected W25 logical scalar payload")
            }
        } else if let selection, selection == (try OpenTypeW24Contract.logicalMapIdentity) {
            guard !scalars.isEmpty,scalars.count <= 16_384,scalars.allSatisfy({OpenTypeW24Contract.logicalScalars.contains($0)}) else {
                throw ContractError.invalid("Unselected W24 logical scalar payload")
            }
        } else if let selection {
            guard selection == (try OpenTypeW23Contract.logicalMapIdentity),
                  scalars.allSatisfy({ OpenTypeW23Contract.logicalScalars.contains($0) }) else {
                throw ContractError.invalid("Unknown W23 selected logical scalar payload")
            }
        } else {
            guard scalars.allSatisfy({ OpenTypeMathContract.semanticScalars.contains($0) }) else {
                throw ContractError.invalid("Unknown/empty O1 semantic scalar payload")
            }
        }
        self.nodeID = nodeID; self.scalars = scalars; self.atomClass = atomClass; self.variant = variant
        self.selection = selection
    }
    private enum CodingKeys: String, CodingKey { case nodeID, scalars, atomClass, variant, selection }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(nodeID: c.decode(NodeID.self, forKey: .nodeID), scalars: c.decode([UInt32].self, forKey: .scalars),
            atomClass: c.decode(AtomClass.self, forKey: .atomClass), variant: c.decode(MathVariant.self, forKey: .variant),
            selection: c.decodeIfPresent(RegistryIdentity.self, forKey: .selection))
    }
}

/// A logical endpoint, never a prepared glyph or placement. Nil is checked
/// against the original null delimiter intent at the projection boundary.
public struct OpenTypeSemanticDelimiter: Codable, Hashable, Sendable {
    public let nodeID: NodeID
    public let logicalScalar: UInt32?
    public let intent: DelimiterIntent
    public let selection: RegistryIdentity?
    public init(nodeID: NodeID, logicalScalar: UInt32?, intent: DelimiterIntent,
                selection: RegistryIdentity? = nil) throws {
        if let selection, selection == (try OpenTypeW26DotlessContract.logicalMapIdentity) {
            guard OpenTypeW26DotlessContract.delimiterIDs.contains(intent.definitionID),
                  logicalScalar.map({OpenTypeW26DotlessContract.logicalScalars.contains($0)}) ?? true else {
                throw ContractError.invalid("Unselected W26 dotless delimiter meaning")
            }
        } else if let selection, selection == (try OpenTypeW25Contract.logicalMapIdentity) {
            guard OpenTypeW25Contract.delimiterIDs.contains(intent.definitionID),
                  logicalScalar.map({OpenTypeW25Contract.logicalScalars.contains($0)}) ?? true else {
                throw ContractError.invalid("Unselected W25 delimiter meaning")
            }
        } else if let selection, selection == (try OpenTypeW24Contract.logicalMapIdentity) {
            guard OpenTypeW24Contract.delimiterIDs.contains(intent.definitionID),
                  logicalScalar.map({OpenTypeW24Contract.logicalScalars.contains($0)}) ?? true else {
                throw ContractError.invalid("Unselected W24 delimiter meaning")
            }
        } else if let selection {
            guard selection == (try OpenTypeW23Contract.logicalMapIdentity),
                  OpenTypeW23Contract.delimiterIDs.contains(intent.definitionID),
                  logicalScalar.map({ OpenTypeW23Contract.logicalScalars.contains($0) }) ?? true else {
                throw ContractError.invalid("Unselected W23 delimiter meaning")
            }
        } else {
            if let logicalScalar {
                guard OpenTypeMathContract.delimiterSemanticScalars.contains(logicalScalar) else {
                    throw ContractError.invalid("Unselected O3 logical delimiter")
                }
            }
            guard intent.side == .left || intent.side == .right, case .automatic = intent.size else {
                throw ContractError.invalid("Unselected O3 endpoint intent/meaning")
            }
        }
        guard let definition = intent.definition, definition.logicalText.unicodeScalars.count <= 1,
              logicalScalar == definition.logicalText.unicodeScalars.first?.value else {
            throw ContractError.invalid("Unselected O3 endpoint intent/meaning")
        }
        self.nodeID = nodeID; self.logicalScalar = logicalScalar; self.intent = intent; self.selection = selection
    }
    private enum CodingKeys: String, CodingKey { case nodeID, logicalScalar, intent, selection }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(nodeID: c.decode(NodeID.self, forKey: .nodeID), logicalScalar: c.decodeIfPresent(UInt32.self, forKey: .logicalScalar),
            intent: c.decode(DelimiterIntent.self, forKey: .intent), selection: c.decodeIfPresent(RegistryIdentity.self, forKey: .selection))
    }
}

/// Portable metadata carrier. B owns finite semantic interpretation/preflight;
/// C must use B's reviewed validation before trusting user-supplied projections.
/// This does not change or replace the original notation tree or logical Core.
public struct OpenTypeSemanticProjection: Codable, Hashable, Sendable {
    public let document: ValidatedNotationDocument
    public let semanticMap: RegistryIdentity
    public let producer: String
    public let atoms: [OpenTypeSemanticAtom]
    public let profile: LayoutProfile
    public let delimiters: [OpenTypeSemanticDelimiter]
    public init(document: ValidatedNotationDocument, semanticMap: RegistryIdentity, producer: String, atoms: [OpenTypeSemanticAtom],
                profile: LayoutProfile = .openTypeO1, delimiters: [OpenTypeSemanticDelimiter] = []) throws {
        let w24 = (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1))) || profile == .openTypeMacroStructuresV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroSymbolsV1 || profile == .openTypeW24 || profile == .openTypeW25 || profile == .openTypeW25V2 || profile == .openTypeW25V3 || profile == .openTypeW25V4 || profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))
        let w23 = profile == .openTypeW23
        let common = w23 || w24
        guard semanticMap == (try OpenTypeMathContract.semanticMapIdentity(for: profile)),
              producer == (try OpenTypeMathContract.projectionProducer(for: profile)) else {
            throw ContractError.invalid("Foreign O1 semantic/source binding")
        }
        if w24 {
            let macroSharedV11 = profile == .openTypeMacroSharedV11
            let macroSharedV15 = profile == .openTypeMacroSharedV15
            let macroSharedV14 = profile == .openTypeMacroSharedV14
            let macroSharedV13 = profile == .openTypeMacroSharedV13
            let macroSharedV12 = profile == .openTypeMacroSharedV12
            let macroSharedV10 = profile == .openTypeMacroSharedV10
            let macroSharedV9 = profile == .openTypeMacroSharedV9
            let macroSharedV8 = profile == .openTypeMacroSharedV8
            let macroSharedV7 = profile == .openTypeMacroSharedV7
            let macroSharedV6 = profile == .openTypeMacroSharedV6
            let macroSharedV5 = profile == .openTypeMacroSharedV5
            let macroSharedV4 = profile == .openTypeMacroSharedV4
            let macroSharedV3 = profile == .openTypeMacroSharedV3
            let macroSharedV2 = profile == .openTypeMacroSharedV2 || macroSharedV3 || macroSharedV4 || macroSharedV5 || macroSharedV6 || macroSharedV7 || macroSharedV8 || macroSharedV9 || macroSharedV10 || macroSharedV11 || macroSharedV12 || macroSharedV13 || macroSharedV14 || macroSharedV15
            let macroShared = profile == .openTypeMacroSharedV1 || macroSharedV2
            let macroBuiltins = profile == .openTypeMacroBuiltinsV1 || macroShared
            let macroDefinitionsV2 = profile == .openTypeMacroDefinitionsV2 || macroBuiltins
            let macroDefinitions = profile == .openTypeMacroDefinitionsV1 || macroDefinitionsV2
            let macroExtendedStructures = (profile == .openTypeMacroStructuresV2 || macroDefinitions)
            let macroStructures = profile == .openTypeMacroStructuresV1
            let macroScripts = profile == .openTypeMacroScriptsV1
            let macro = macroExtendedStructures || macroStructures || macroScripts || profile == .openTypeMacroSymbolsV1
            guard document.schemaVersion == (macroSharedV15 ? MacroCompilationContract.sharedV15NotationSchemaVersion : macroSharedV14 ? MacroCompilationContract.sharedV14NotationSchemaVersion : macroSharedV13 ? MacroCompilationContract.sharedV13NotationSchemaVersion : macroSharedV12 ? MacroCompilationContract.sharedV12NotationSchemaVersion : macroSharedV11 ? MacroCompilationContract.sharedV11NotationSchemaVersion : macroSharedV10 ? MacroCompilationContract.sharedV10NotationSchemaVersion : macroSharedV9 ? MacroCompilationContract.sharedV9NotationSchemaVersion : macroSharedV8 ? MacroCompilationContract.sharedV8NotationSchemaVersion : macroSharedV7 ? MacroCompilationContract.sharedV7NotationSchemaVersion : macroSharedV6 ? MacroCompilationContract.sharedV6NotationSchemaVersion : macroSharedV5 ? MacroCompilationContract.sharedV5NotationSchemaVersion : macroSharedV4 ? MacroCompilationContract.sharedV4NotationSchemaVersion : macroSharedV3 ? MacroCompilationContract.sharedV3NotationSchemaVersion : macroSharedV2 ? MacroCompilationContract.sharedV2NotationSchemaVersion : macroShared ? MacroCompilationContract.sharedNotationSchemaVersion : macroBuiltins ? MacroCompilationContract.builtinsNotationSchemaVersion : macroDefinitionsV2 ? MacroCompilationContract.definitionsV2NotationSchemaVersion : macroDefinitions ? MacroCompilationContract.definitionsNotationSchemaVersion : macroExtendedStructures ? MacroCompilationContract.structuresV2NotationSchemaVersion : macroStructures ? MacroCompilationContract.structuresNotationSchemaVersion : macroScripts ? MacroCompilationContract.scriptsNotationSchemaVersion : macro ? MacroCompilationContract.notationSchemaVersion : W24Contract.notationSchemaVersion),
                  document.draft.atomContractRevision == FeatureContract.revision,
                  document.draft.registry == (try W24Contract.sourceRegistry),
                  document.draft.sources.primary.profile == W24Contract.sourceProfile,
                  document.draft.producer == .compatibilityCompiler(revision: macroSharedV15 ? MacroCompilationContract.sharedV15CompilerProducer : macroSharedV14 ? MacroCompilationContract.sharedV14CompilerProducer : macroSharedV13 ? MacroCompilationContract.sharedV13CompilerProducer : macroSharedV12 ? MacroCompilationContract.sharedV12CompilerProducer : macroSharedV11 ? MacroCompilationContract.sharedV11CompilerProducer : macroSharedV10 ? MacroCompilationContract.sharedV10CompilerProducer : macroSharedV9 ? MacroCompilationContract.sharedV9CompilerProducer : macroSharedV8 ? MacroCompilationContract.sharedV8CompilerProducer : macroSharedV7 ? MacroCompilationContract.sharedV7CompilerProducer : macroSharedV6 ? MacroCompilationContract.sharedV6CompilerProducer : macroSharedV5 ? MacroCompilationContract.sharedV5CompilerProducer : macroSharedV4 ? MacroCompilationContract.sharedV4CompilerProducer : macroSharedV3 ? MacroCompilationContract.sharedV3CompilerProducer : macroSharedV2 ? MacroCompilationContract.sharedV2CompilerProducer : macroShared ? MacroCompilationContract.sharedCompilerProducer : macroBuiltins ? MacroCompilationContract.builtinsCompilerProducer : macroDefinitionsV2 ? MacroCompilationContract.definitionsV2CompilerProducer : macroDefinitions ? MacroCompilationContract.definitionsCompilerProducer : macroExtendedStructures ? MacroCompilationContract.structuresV2CompilerProducer : macroStructures ? MacroCompilationContract.structuresCompilerProducer : macroScripts ? MacroCompilationContract.scriptsCompilerProducer : macro ? MacroCompilationContract.compilerProducer : W24Contract.compilerProducer) else {
                throw ContractError.invalid("Foreign W24 semantic/source binding")
            }
        } else if w23 {
            guard document.schemaVersion == FeatureContract.schemaVersion,
                  document.draft.atomContractRevision == FeatureContract.revision,
                  document.draft.registry == (try W23Contract.sourceRegistry),
                  document.draft.sources.primary.profile == W23Contract.sourceProfile,
                  document.draft.producer == .compatibilityCompiler(revision: W23Contract.compilerProducer) else {
                throw ContractError.invalid("Foreign W23 common semantic/source binding")
            }
        } else {
            guard document.draft.registry == (try OpenTypeMathContract.sourceRegistry),
                  document.draft.producer == .compatibilityCompiler(revision: "W16.B.TeX.features-dotless.v1") else {
                throw ContractError.invalid("Foreign O1 semantic/source binding")
            }
        }
        guard atoms.count <= document.budgets.nodes else { throw ContractError.limitExceeded("O1 projection nodes") }
        guard profile == .openTypeO3 || common || delimiters.isEmpty else { throw ContractError.invalid("Delimiter payload requires O3") }
        var expected: [NodeID: NotationNode] = [:], expectedDelimiters: [NodeID: NotationNode] = [:]
        for n in document.draft.nodes {
            if case .atom = n.kind {
                if (profile == .openTypeO3 || common) && n.delimiterIntent != nil { expectedDelimiters[n.id] = n }
                else { expected[n.id] = n }
            } else if common, case .largeOperator = n.kind { expected[n.id] = n }
        }
        var seen = Set<NodeID>(), count = 0
        let cap = min(document.budgets.tokens, document.budgets.drawOperations)
        for atom in atoms {
            guard seen.insert(atom.nodeID).inserted, let n = expected[atom.nodeID],
                  (common ? atom.selection == semanticMap : atom.selection == nil) else {
                throw ContractError.invalid("O1 atom identity/class/variant mismatch")
            }
            switch n.kind {
            case .atom(_, let role, let cls, let variant):
                guard (role != .text || (w24 && n.operatorNameAtom != nil)), atom.atomClass == cls, atom.variant == variant else {
                    throw ContractError.invalid("O1 atom identity/class/variant mismatch")
                }
            case .largeOperator where common:
                guard atom.atomClass == .operator, atom.variant == .normal else {
                    throw ContractError.invalid("W23 symbolic operator intent mismatch")
                }
            default: throw ContractError.invalid("O1 atom identity/class/variant mismatch")
            }
            guard atom.scalars.count <= cap - count else { throw ContractError.limitExceeded("O1 aggregate semantic payload") }
            count += atom.scalars.count
        }
        var seenDelimiters = Set<NodeID>()
        for delimiter in delimiters {
            guard seenDelimiters.insert(delimiter.nodeID).inserted,
                  let node = expectedDelimiters[delimiter.nodeID], let intent = node.delimiterIntent,
                  let definition = intent.definition, delimiter.intent == intent,
                  (common ? delimiter.selection == semanticMap : delimiter.selection == nil) else {
                throw ContractError.invalid("Foreign O3 delimiter node/intent")
            }
            if !common {
                guard intent.side == .left || intent.side == .right, case .automatic = intent.size else {
                    throw ContractError.invalid("Foreign O3 delimiter node/intent")
                }
            }
            let logical = definition.logicalText.unicodeScalars.map(\.value)
            guard logical.count <= 1, delimiter.logicalScalar == logical.first else { throw ContractError.invalid("O3 delimiter meaning mismatch") }
            guard count < cap else { throw ContractError.limitExceeded("O3 aggregate semantic payload") }
            count += 1
        }
        guard seenDelimiters == Set(expectedDelimiters.keys),
              delimiters.map(\.nodeID) == document.draft.nodes.filter({ expectedDelimiters[$0.id] != nil }).map(\.id) else {
            throw ContractError.invalid("Incomplete or reordered O3 delimiters")
        }
        guard seen == Set(expected.keys) else { throw ContractError.invalid("Incomplete O1 semantic atom coverage") }
        if profile != .openTypeO1 {
            let originalOrder = document.draft.nodes.compactMap { n -> NodeID? in
                if expected[n.id] != nil { return n.id }; return nil
            }
            guard atoms.map(\.nodeID) == originalOrder else { throw ContractError.invalid("OpenType atom order differs from original document") }
        }
        self.document = document; self.semanticMap = semanticMap; self.producer = producer; self.atoms = atoms
        self.profile = profile; self.delimiters = delimiters
    }
    private enum CodingKeys: String, CodingKey { case document, semanticMap, producer, atoms, profile, delimiters }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(document: c.decode(ValidatedNotationDocument.self, forKey: .document), semanticMap: c.decode(RegistryIdentity.self, forKey: .semanticMap),
            producer: c.decode(String.self, forKey: .producer), atoms: c.decode([OpenTypeSemanticAtom].self, forKey: .atoms),
            profile: c.decodeIfPresent(LayoutProfile.self, forKey: .profile) ?? .openTypeO1,
            delimiters: c.decodeIfPresent([OpenTypeSemanticDelimiter].self, forKey: .delimiters) ?? [])
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(document, forKey: .document); try c.encode(semanticMap, forKey: .semanticMap)
        try c.encode(producer, forKey: .producer); try c.encode(atoms, forKey: .atoms)
        // Old O1 wire bytes/decoder meaning remain frozen; new profiles are explicit.
        if profile != .openTypeO1 { try c.encode(profile, forKey: .profile) }
        if !delimiters.isEmpty { try c.encode(delimiters, forKey: .delimiters) }
    }
}
