import Foundation

/// Explicit versioned admissions. Selecting a binding does not claim that the
/// current request compiled, projected, rendered or compared successfully.
package enum AdmittedNativeSelection: String, Codable, CaseIterable, Hashable, Sendable {
    /// Carried-forward finite CLI availability; consumer/quality qualification is separate.
    case e24CompatibilityEveryday = "e24-compatibility-everyday-v1"
    case e24OpenTypeEveryday = "e24-opentype-everyday-v1"
    /// Bounded, self-reviewed structural capability; not an RC1 or visual admission.
    case rc1OpenTypeStructural = "rc1-opentype-structural-v1"
    /// Six-case, self-reviewed candidate; visual and Lab qualification are separate.
    case rc1OpenTypeBraceLabels = "rc1-opentype-brace-labels-v1"

    package var isEverydaySource: Bool {
        self == .e24CompatibilityEveryday || self == .e24OpenTypeEveryday || self == .rc1OpenTypeStructural || self == .rc1OpenTypeBraceLabels
    }
}

/// Value-only public handoff. The canonical tuple is strict on construction and
/// decode; old reports/default contexts are not migrated by reading this DTO.
package struct AdmittedNativeBinding: Codable, Hashable, Sendable {
    package let revision: String
    package let selection: AdmittedNativeSelection
    package let registry: RegistryIdentity
    package let compilerProducer: String
    package let profile: LayoutProfile
    package let preparationContext: String
    package let providerProducer: String
    package let metricsProducer: String
    package let layoutProducer: String
    package let projectionProducer: String?
    package let semanticMap: RegistryIdentity?
    package let cardSHA256: SHA256Digest
    package let admissionSHA: String
    package let operationSHA: String
    package let rendererProducer: String
    package init(_ selection: AdmittedNativeSelection) throws {
        self.selection = selection
        revision = selection == .rc1OpenTypeBraceLabels ? "RC1.brace-label-native-binding.v1"
            : selection == .rc1OpenTypeStructural ? "RC1.structural-native-binding.v1" : "E25.W24-native-binding.v1"
        rendererProducer = "W01.D.quartz.v1"
        switch selection {
        case .rc1OpenTypeBraceLabels:
            registry = try W24Contract.sourceRegistry
            compilerProducer = W24Contract.compilerProducer
            profile = .openTypeRC1BraceLabelsV1
            preparationContext = profile.rawValue
            providerProducer = OpenTypeW26DotlessContract.providerProducer
            metricsProducer = OpenTypeW26DotlessContract.metricsRevision
            layoutProducer = "RC1.C.opentype-layout.brace-labels.v1"
            projectionProducer = OpenTypeW26DotlessContract.projectionProducer
            semanticMap = try OpenTypeW26DotlessContract.logicalMapIdentity
            cardSHA256 = try SHA256Digest("78fb9497f118b17aafcb0c3c68f45725223f35825b14eedd96782fbd400bd185")
            admissionSHA = "8df86cc3442ca1cc51856243361a1081d47cc3d6"
            operationSHA = "1db2eda6aeeecec4604c2a99367e942b7ab88cda"
        case .rc1OpenTypeStructural:
            registry = try W24Contract.sourceRegistry
            compilerProducer = W24Contract.compilerProducer
            profile = .openTypeW25V5
            preparationContext = profile.rawValue
            providerProducer = OpenTypeW26DotlessContract.providerProducer
            metricsProducer = OpenTypeW26DotlessContract.metricsRevision
            layoutProducer = OpenTypeW26DotlessContract.layoutProducer
            projectionProducer = OpenTypeW26DotlessContract.projectionProducer
            semanticMap = try OpenTypeW26DotlessContract.logicalMapIdentity
            cardSHA256 = try SHA256Digest("110cf20214f2538f4cf560fbb4a0af2d6df7c3efc5f3f0e40f5f3985339e3341")
            admissionSHA = "2771b2c345ad1890a0b96b36437f24abe42fa53f"
            operationSHA = "1cc05933c087ad8ff7e35fc9fae8bfd9abcc635f"
        case .e24CompatibilityEveryday, .e24OpenTypeEveryday:
            registry = try W24Contract.sourceRegistry
            compilerProducer = W24Contract.compilerProducer
            let compatibility = selection == .e24CompatibilityEveryday
            profile = compatibility ? .rhoeTeXW24 : .openTypeW24
            preparationContext = compatibility ? "W24.C.katex-everyday.v1" : profile.rawValue
            providerProducer = compatibility ? "W24.C.katex-provider.everyday.v1" : "W24.C.opentype-provider.everyday.v1"
            metricsProducer = compatibility ? "W24.C.katex-metrics.everyday.v1" : OpenTypeW24Contract.metricsRevision
            layoutProducer = compatibility ? "W24.C.katex-layout.everyday.v1" : "W24.C.opentype-layout.everyday.v1"
            if compatibility {
                projectionProducer = nil; semanticMap = nil
            } else {
                projectionProducer = W24Contract.openTypeProjectionProducer
                semanticMap = try OpenTypeW24Contract.logicalMapIdentity
            }
            cardSHA256 = try SHA256Digest(compatibility
                ? "bfc309e28108e11903cd8853d42ba5dba5ca33b8e3cac744fdd088547e251185"
                : "44d342e559f82de9aa340ff4097981b66ba208259631a9e311310b1d6fbe9d5c")
            admissionSHA = "6bbb00fd3632bd119f4a191af084b8a578f140dd"
            operationSHA = "15a4250ebd79cba20cf8d7aaae77f68128fa2ab5"
        }
    }

    /// Canonical binding fields are the shared semantic-plane authority.
    package var requiresSemanticProjection: Bool { projectionProducer != nil }

    /// Preserve every historical Core target; F uses its actually tested lane.
    package var coreTarget: CoreTarget {
        .presentationW23
    }

    private enum CodingKeys: String, CodingKey {
        case revision
        case selection
        case registry
        case compilerProducer
        case profile
        case preparationContext
        case providerProducer
        case metricsProducer
        case layoutProducer
        case projectionProducer
        case semanticMap
        case cardSHA256
        case admissionSHA
        case operationSHA
        case rendererProducer
    }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(c.decode(AdmittedNativeSelection.self, forKey: .selection))
        guard try c.decode(String.self, forKey: .revision) == revision else { throw ContractError.invalid("Native binding revision mismatch") }
        guard try c.decode(RegistryIdentity.self, forKey: .registry) == registry else { throw ContractError.invalid("Native binding registry mismatch") }
        guard try c.decode(String.self, forKey: .compilerProducer) == compilerProducer else { throw ContractError.invalid("Native binding compilerProducer mismatch") }
        guard try c.decode(LayoutProfile.self, forKey: .profile) == profile else { throw ContractError.invalid("Native binding profile mismatch") }
        guard try c.decode(String.self, forKey: .preparationContext) == preparationContext else { throw ContractError.invalid("Native binding preparationContext mismatch") }
        guard try c.decode(String.self, forKey: .providerProducer) == providerProducer else { throw ContractError.invalid("Native binding providerProducer mismatch") }
        guard try c.decode(String.self, forKey: .metricsProducer) == metricsProducer else { throw ContractError.invalid("Native binding metricsProducer mismatch") }
        guard try c.decode(String.self, forKey: .layoutProducer) == layoutProducer else { throw ContractError.invalid("Native binding layoutProducer mismatch") }
        guard try c.decodeIfPresent(String.self, forKey: .projectionProducer) == projectionProducer else { throw ContractError.invalid("Native binding projectionProducer mismatch") }
        guard try c.decodeIfPresent(RegistryIdentity.self, forKey: .semanticMap) == semanticMap else { throw ContractError.invalid("Native binding semanticMap mismatch") }
        guard try c.decode(SHA256Digest.self, forKey: .cardSHA256) == cardSHA256 else { throw ContractError.invalid("Native binding cardSHA256 mismatch") }
        guard try c.decode(String.self, forKey: .admissionSHA) == admissionSHA else { throw ContractError.invalid("Native binding admissionSHA mismatch") }
        guard try c.decode(String.self, forKey: .operationSHA) == operationSHA else { throw ContractError.invalid("Native binding operationSHA mismatch") }
        guard try c.decode(String.self, forKey: .rendererProducer) == rendererProducer else { throw ContractError.invalid("Native binding rendererProducer mismatch") }
    }
}
