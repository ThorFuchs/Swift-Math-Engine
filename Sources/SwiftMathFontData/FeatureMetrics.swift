import SwiftMathModel

/// Finite physical realization of the pinned accent.ts textord + makeOrd route.
/// This does not admit source symbols or alter the shared semantic registry.
/// Requested alphabet is explicit; default Main is the pinned bundled text route.
package enum KaTeXFeatureMetrics {
    package static let revision = "W16.C.feature-physical-recipes.v1"
    package struct Accent: Sendable {
        package let face: KaTeXFace
        package let scalar: UInt32
        package let metrics: KaTeXCharacterMetrics
    }
    package static func accent(_ kind: DecorationKind, alphabet: MathAlphabet?) throws -> Accent {
        let scalar: UInt32
        switch kind {
        case .acute: scalar = 0x2ca
        case .grave: scalar = 0x2cb
        case .ddot: scalar = 0xa8
        case .tilde: scalar = 0x7e
        case .bar: scalar = 0x2c9
        case .breve: scalar = 0x2d8
        case .check: scalar = 0x2c7
        case .hat: scalar = 0x5e
        case .dot: scalar = 0x2d9
        case .mathring: scalar = 0x2da
        default: throw ContractError.invalid("Decoration has no finite accent glyph recipe")
        }
        let requested: KaTeXFace
        switch alphabet {
        case nil, .roman: requested = .main
        case .textItalic: requested = .mainItalic
        case .bold, .boldSymbol: requested = .mainBold // accent is textord, never mathord
        case .normal: requested = .mathItalic
        case .sansItalic: requested = .sansSerifItalic
        case .doubleStruck: requested = .ams
        case .calligraphic: requested = .caligraphic
        case .fraktur: requested = .fraktur
        case .script: requested = .script
        case .sans: requested = .sansSerif
        case .typewriter: requested = .typewriter
        }
        let face: KaTeXFace = KaTeXMetrics.character(scalar, face: requested) == nil ? .main : requested
        guard let raw = KaTeXMetrics.character(scalar, face: face),
              let physical = KaTeXMetrics.physicalAdvance(scalar, face: face),
              abs(raw.advance - physical) <= 0.0011 else {
            throw ContractError.invalid("Finite accent raw/physical mismatch")
        }
        return .init(face: face, scalar: scalar, metrics: raw)
    }
    package static func scalars(face: KaTeXFace) -> [UInt32] {
        let kinds: [DecorationKind] = [.acute,.grave,.ddot,.tilde,.bar,.breve,.check,.hat,.dot,.mathring]
        let alphabets: [MathAlphabet?] = [nil,.roman,.textItalic,.bold,.normal,.sansItalic,.doubleStruck,
                                         .calligraphic,.fraktur,.script,.sans,.typewriter,.boldSymbol]
        return Set(kinds.flatMap { kind in alphabets.compactMap { alphabet -> UInt32? in
            guard let recipe = try? accent(kind, alphabet: alphabet), recipe.face == face else { return nil }
            return recipe.scalar
        } }).sorted()
    }
    static func validateAll() throws {
        for kind: DecorationKind in [.acute,.grave,.ddot,.tilde,.bar,.breve,.check,.hat,.dot,.mathring] {
            for alphabet: MathAlphabet? in [nil,.roman,.textItalic,.bold,.normal,.sansItalic,.doubleStruck,
                                           .calligraphic,.fraktur,.script,.sans,.typewriter,.boldSymbol] {
                _ = try accent(kind, alphabet: alphabet)
            }
        }
    }
}

extension KaTeXPreparationContext {
    package func validateFeatureSelection(_ selection: FeatureSelection?, registry: RegistryIdentity?) throws {
        guard usesFeatureContract == (selection != nil) else {
            throw ContractError.invalid("Feature preparation requires its explicit selection; old contexts prohibit it")
        }
        if let selection {
            if self == .w24EverydaySource {
                guard selection.tier == .stretch, selection.registry == registry,
                      selection.registry == (try W24Contract.sourceRegistry) else {
                    throw ContractError.invalid("W24 preparation requires its exact everyday source registry/tier")
                }
                try KaTeXFeatureMetrics.validateAll()
                return
            }
            if rawValue == "W23.C.katex-raw-data-literal.v1" {
                guard selection.tier == .stretch, selection.registry == registry,
                      selection.registry == (try RawDataContract.sourceRegistry) else {
                    throw ContractError.invalid("Raw literal preparation requires its exact source registry/tier")
                }
                try KaTeXFeatureMetrics.validateAll()
                return
            }
            // Exact new context only. Its actual C-owned enum/producers join
            // separately; old contexts do not gain this selection or geometry.
            if rawValue == "W23.C.katex-common.v1" {
                guard selection.tier == .stretch, selection.registry == registry,
                      selection.registry == (try W23Contract.sourceRegistry) else {
                    throw ContractError.invalid("W23 preparation requires its exact source registry/tier")
                }
                try KaTeXFeatureMetrics.validateAll()
                return
            }
            if self == .featuresConvergenceDotless || self == .featuresEmptyFractions {
                guard selection.tier == .stretch, selection.registry == registry,
                      selection.registry == (try FeatureContract.convergenceSourceRegistry) else {
                    throw ContractError.invalid("Convergence preparation requires exact W19 registry/tier")
                }
                try KaTeXFeatureMetrics.validateAll()
                return
            }
            if self == .featuresStretchDotlessV2 {
                guard selection.tier == .stretch, selection.registry == registry,
                      selection.registry.revision == "E18.features-stretch-dotless.v2",
                      selection.registry.digest.hex == "8db1330b7a9ac43646ee44815e1ea59df0a90c2fe65d3630ed01de55156e40cb" else {
                    throw ContractError.invalid("Compatibility registration preparation requires the exact E18 stretch V2 registry/tier")
                }
                try KaTeXFeatureMetrics.validateAll()
                return
            }
            if self == .featuresDisplayDotlessV2 {
                guard selection.tier == .stretch, selection.registry == registry,
                      selection.registry.revision == "E18.features-display-dotless.v2",
                      selection.registry.digest.hex == "e727e3e79122373e1daedef5bb9d2d692b6dd5b096d7de9a1a1d602d51ee064a" else {
                    throw ContractError.invalid("Compatibility registration preparation requires the exact E18 display V2 registry/tier")
                }
                try KaTeXFeatureMetrics.validateAll()
                return
            }
            if usesCompatibilityDisplayContract {
                guard selection.tier == .stretch, selection.registry == registry,
                      selection.registry.revision == "E18.features-display-dotless.v1",
                      selection.registry.digest.hex == "f838c82d6e7e2e924f7c2999842649f0ff8e080ac16fc8cbcabcfc18e9a511b6" else {
                    throw ContractError.invalid("Compatibility display preparation requires the exact E18 registry/tier")
                }
                try KaTeXFeatureMetrics.validateAll()
                return
            }
            if usesCompatibilityStretchContract {
                guard selection.tier == .stretch, selection.registry == registry,
                      selection.registry.revision == "E18.features-stretch-dotless.v1",
                      selection.registry.digest.hex == "913ddb25ef9441ee2ff35d200cc9e38e186009f4b8a14ea81664d0c8da7d41cc" else {
                    throw ContractError.invalid("Compatibility stretch preparation requires the exact E18 registry/tier")
                }
                try KaTeXFeatureMetrics.validateAll()
                return
            }
            let revision = usesFeatureDotlessContract ? "E16.features-primary-dotless.v1" : "E16.features-primary.v1"
            let digest = usesFeatureDotlessContract
                ? "cebd4fe1d6a8631ac0daa31597683a6358f765cf4f0a4e0d98d24bb7ef0e19f2"
                : "e80c9efe98db136298512a12597e6cb04a233af93817ddf8565750317a12b363"
            guard selection.tier == .primary, selection.registry == registry,
                  selection.registry.revision == revision, selection.registry.digest.hex == digest else {
                throw ContractError.invalid("Feature preparation requires the exact E16 primary registry/tier")
            }
            try KaTeXFeatureMetrics.validateAll()
        }
    }
}
